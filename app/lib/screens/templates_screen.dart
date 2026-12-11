import 'package:material_ui/material_ui.dart';

import '../models/calendar_layer.dart';
import '../services/api_exceptions.dart';
import '../state/calendar_controller.dart';
import '../utils/colors.dart';

class TemplatesScreen extends StatefulWidget {
  const TemplatesScreen({super.key, required this.controller});

  final CalendarController controller;

  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends State<TemplatesScreen> {
  bool _busy = false;
  List<TaskTemplate>? _optimistic;

  Future<void> _edit([TaskTemplate? template]) async {
    final controller = widget.controller;
    final input = await showDialog<TaskTemplateInput>(
      context: context,
      builder: (_) => _TemplateDialog(calendars: controller.calendars, template: template),
    );
    if (!mounted || input == null) return;
    await _change(() async {
      if (template == null) {
        await controller.api.createTemplate(input);
      } else {
        await controller.api.updateTemplate(template.id, input.toJson());
      }
    });
  }

  Future<void> _delete(TaskTemplate template) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Şablonu sil'),
        content: Text('“${template.title}” şablonu silinsin mi?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Sil')),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _change(() => widget.controller.api.deleteTemplate(template.id));
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (_busy || oldIndex == newIndex) return;
    final controller = widget.controller;
    final reordered = List<TaskTemplate>.of(controller.templates);
    if (oldIndex < 0 ||
        oldIndex >= reordered.length ||
        newIndex < 0 ||
        newIndex >= reordered.length) {
      return;
    }
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    await _change(
      () => controller.api.reorderTemplates([for (final template in reordered) template.id]),
      reordered,
    );
  }

  Future<void> _change([Future<void> Function()? mutation, List<TaskTemplate>? optimistic]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _optimistic = optimistic;
    });
    final controller = widget.controller;
    var reloading = mutation == null;
    try {
      await mutation?.call();
      reloading = true;
      await controller.reloadTemplates();
    } catch (error) {
      if (mounted) {
        final message = error is ApiException ? error.message : 'Şablon işlemi tamamlanamadı.';
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(reloading ? 'Şablon listesi yenilenemedi. $message' : message),
              action: reloading ? SnackBarAction(label: 'Tekrar dene', onPressed: _change) : null,
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _optimistic = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final templates = _optimistic ?? controller.templates;
        final atLimit = templates.length >= TaskTemplate.limit;
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(
            title: Text('Şablonlarım (${templates.length} / ${TaskTemplate.limit})'),
            actions: [
              IconButton(
                tooltip: 'Şablon ekle',
                onPressed: _busy || atLimit || controller.calendars.isEmpty ? null : _edit,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          body: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (templates.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      'Sırayı değiştirmek için tutamaktan sürükle',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (atLimit) const ListTile(title: Text('En fazla ${TaskTemplate.limit} şablon')),
                if (templates.isEmpty) const ListTile(title: Text('Henüz şablon yok.')),
              ],
            ),
            itemCount: templates.length,
            onReorderItem: _reorder,
            itemBuilder: (context, index) {
              final template = templates[index];
              return ListTile(
                key: ValueKey(template.id),
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: 'Sıralamak için sürükle',
                      child: ReorderableDragStartListener(
                        index: index,
                        enabled: !_busy,
                        child: MouseRegion(
                          cursor: _busy ? SystemMouseCursors.basic : SystemMouseCursors.grab,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(
                              Icons.drag_handle,
                              color: _busy ? theme.disabledColor : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.circle,
                      size: 16,
                      color: parseHexColor(
                        template.color ?? controller.calendarOf(template.calendarId)?.color,
                      ),
                    ),
                  ],
                ),
                title: Text(template.title),
                subtitle: Text(
                  ['${template.durationMinutes} dk', ?template.defaultStartTime].join(' · '),
                ),
                onTap: _busy ? null : () => _edit(template),
                trailing: PopupMenuButton<String>(
                  enabled: !_busy,
                  tooltip: 'Şablon seçenekleri',
                  onSelected: (_) => _delete(template),
                  itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('Sil'))],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

const _presets = [15, 30, 45, 60, 90, 120];
const _custom = -1;
const _noReminder = -2;
const _reminders = {
  _noReminder: 'Yok',
  0: 'Tam vaktinde',
  10: '10 dk',
  30: '30 dk',
  60: '1 sa',
  1440: '1 gün',
  _custom: 'Özel',
};

class _TemplateDialog extends StatefulWidget {
  const _TemplateDialog({required this.calendars, required this.template});

  final List<CalendarLayer> calendars;
  final TaskTemplate? template;

  @override
  State<_TemplateDialog> createState() => _TemplateDialogState();
}

class _TemplateDialogState extends State<_TemplateDialog> {
  final _form = GlobalKey<FormState>();
  late String _title;
  late int _duration;
  late int _customDuration;
  late int _reminder;
  late int? _customReminder;
  String? _calendarId;
  String? _color;
  TimeOfDay? _time;

  @override
  void initState() {
    super.initState();
    final template = widget.template;
    _customDuration = template?.durationMinutes ?? 60;
    _duration = _presets.contains(_customDuration) ? _customDuration : _custom;
    _customReminder = template?.reminderMinutesBefore;
    final reminder = _customReminder ?? _noReminder;
    _reminder = _reminders.containsKey(reminder) ? reminder : _custom;
    _calendarId = widget.calendars.any((calendar) => calendar.id == template?.calendarId)
        ? template!.calendarId
        : widget.calendars.firstOrNull?.id;
    _color = template?.color;
    if (template?.defaultStartTime case final time?) {
      _time = TimeOfDay(
        hour: int.parse(time.substring(0, 2)),
        minute: int.parse(time.substring(3, 5)),
      );
    }
  }

  String? get _formattedTime {
    final time = _time;
    if (time == null) return null;
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _time ?? TimeOfDay.now(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (mounted && time != null) setState(() => _time = time);
  }

  void _save() {
    final form = _form.currentState!;
    if (!form.validate()) return;
    form.save();
    Navigator.of(context).pop(
      TaskTemplateInput(
        title: _title,
        durationMinutes: _duration == _custom ? _customDuration : _duration,
        calendarId: _calendarId!,
        color: _color,
        reminderMinutesBefore: switch (_reminder) {
          _noReminder => null,
          _custom => _customReminder,
          _ => _reminder,
        },
        defaultStartTime: _formattedTime,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final originalColor = widget.template?.color;
    return AlertDialog(
      title: Text(widget.template == null ? 'Yeni şablon' : 'Şablonu düzenle'),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                initialValue: widget.template?.title,
                decoration: const InputDecoration(labelText: 'Başlık'),
                textCapitalization: TextCapitalization.sentences,
                validator: (value) {
                  final length = value!.trim().runes.length;
                  return length < 1 || length > 60 ? 'Başlık 1–60 karakter olmalı.' : null;
                },
                onSaved: (value) => _title = value!.trim(),
              ),
              DropdownButtonFormField<int>(
                initialValue: _duration,
                decoration: const InputDecoration(labelText: 'Süre'),
                items: [
                  for (final duration in _presets)
                    DropdownMenuItem(value: duration, child: Text('$duration dk')),
                  const DropdownMenuItem(value: _custom, child: Text('Özel')),
                ],
                onChanged: (value) => setState(() => _duration = value!),
              ),
              if (_duration == _custom)
                TextFormField(
                  initialValue: _customDuration.toString(),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Özel süre (dk)'),
                  validator: (value) {
                    final minutes = int.tryParse(value!.trim(), radix: 10);
                    return minutes == null || minutes < 5 || minutes > 1440
                        ? 'Süre 5–1440 dakika arasında olmalı.'
                        : null;
                  },
                  onChanged: (value) {
                    _customDuration = int.tryParse(value.trim(), radix: 10) ?? 60;
                  },
                ),
              DropdownButtonFormField<String>(
                initialValue: _calendarId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Takvim'),
                items: [
                  for (final calendar in widget.calendars)
                    DropdownMenuItem(value: calendar.id, child: Text(calendar.name)),
                ],
                onChanged: (value) => setState(() => _calendarId = value),
              ),
              const SizedBox(height: 12),
              Text('Renk', style: Theme.of(context).textTheme.labelLarge),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Yok'),
                    selected: _color == null,
                    onSelected: (_) => setState(() => _color = null),
                  ),
                  for (final hex in {...palette, ?originalColor})
                    ChoiceChip(
                      tooltip: hex,
                      label: Icon(Icons.circle, size: 16, color: parseHexColor(hex)),
                      selected: _color == hex,
                      onSelected: (_) => setState(() => _color = hex),
                    ),
                ],
              ),
              DropdownButtonFormField<int>(
                initialValue: _reminder,
                decoration: const InputDecoration(labelText: 'Hatırlatma'),
                items: [
                  for (final MapEntry(key: value, value: label) in _reminders.entries)
                    DropdownMenuItem(value: value, child: Text(label)),
                ],
                onChanged: (value) => setState(() => _reminder = value!),
              ),
              if (_reminder == _custom)
                TextFormField(
                  initialValue: _customReminder?.toString(),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Özel hatırlatma (dk)'),
                  validator: (value) {
                    final minutes = int.tryParse(value!.trim(), radix: 10);
                    return minutes == null || minutes < 0
                        ? '0 veya daha büyük bir sayı gir.'
                        : null;
                  },
                  onChanged: (value) => _customReminder = int.tryParse(value.trim(), radix: 10),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Varsayılan başlangıç saati'),
                subtitle: Text(_formattedTime ?? 'Yok'),
                onTap: _pickTime,
                trailing: _time == null
                    ? const Icon(Icons.schedule)
                    : IconButton(
                        tooltip: 'Varsayılan saati kaldır',
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _time = null),
                      ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Vazgeç')),
        FilledButton(onPressed: _calendarId == null ? null : _save, child: const Text('Kaydet')),
      ],
    );
  }
}
