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

  Future<void> _copy(TaskTemplate template) async {
    final controller = widget.controller;
    if (controller.templates.length >= TaskTemplate.limit) return;
    final copied = TaskTemplate(
      id: template.id,
      title: _copyTitle(template.title),
      durationMinutes: template.durationMinutes,
      calendarId: template.calendarId,
      color: template.color,
      reminderMinutesBefore: template.reminderMinutesBefore,
      defaultStartTime: template.defaultStartTime,
      description: template.description,
      location: template.location,
      instructor: template.instructor,
      subTemplates: [
        for (var i = 0; i < template.subTemplates.length; i++)
          TaskSubTemplate(
            id: 'sub-${DateTime.now().microsecondsSinceEpoch}-$i',
            title: template.subTemplates[i].title,
            durationMinutes: template.subTemplates[i].durationMinutes,
            color: template.subTemplates[i].color,
            description: template.subTemplates[i].description,
            location: template.subTemplates[i].location,
            instructor: template.subTemplates[i].instructor,
            reminderMinutesBefore: template.subTemplates[i].reminderMinutesBefore,
            defaultStartTime: template.subTemplates[i].defaultStartTime,
          ),
      ],
    );
    final input = await showDialog<TaskTemplateInput>(
      context: context,
      builder: (_) =>
          _TemplateDialog(calendars: controller.calendars, template: copied, isCopy: true),
    );
    if (!mounted || input == null) return;
    await _change(() => controller.api.createTemplate(input));
  }

  Future<void> _editSubTemplate(TaskTemplate template, [TaskSubTemplate? sub]) async {
    final controller = widget.controller;
    final kind = controller.calendarOf(template.calendarId)?.kind ?? 'personal';
    final result = await showDialog<TaskSubTemplate>(
      context: context,
      builder: (_) => _SubTemplateDialog(parent: template, calendarKind: kind, subTemplate: sub),
    );
    if (!mounted || result == null) return;
    final updatedSubs = [
      for (final item in template.subTemplates)
        if (sub != null && item.id == sub.id) result else item,
      if (sub == null) result,
    ];
    await _change(
      () => controller.api.updateTemplate(template.id, {
        'subTemplates': [for (final item in updatedSubs) item.toJson()],
      }),
    );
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

  String _subtitleFor(TaskTemplate template) {
    return [
      '${template.durationMinutes} dk',
      ?template.defaultStartTime,
      ?template.location,
      ?template.instructor,
      if (template.subTemplates.isNotEmpty) '${template.subTemplates.length} alt şablon',
    ].join(' · ');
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
              final baseColor = parseHexColor(
                template.color ?? controller.calendarOf(template.calendarId)?.color,
              );
              return Column(
                key: ValueKey(template.id),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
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
                        Icon(Icons.circle, size: 16, color: baseColor),
                      ],
                    ),
                    title: Text(template.title),
                    subtitle: Text(_subtitleFor(template)),
                    onTap: _busy ? null : () => _edit(template),
                    trailing: PopupMenuButton<String>(
                      enabled: !_busy,
                      tooltip: 'Şablon seçenekleri',
                      onSelected: (action) {
                        switch (action) {
                          case 'edit':
                            _edit(template);
                          case 'add_sub':
                            _editSubTemplate(template);
                          case 'copy':
                            _copy(template);
                          case 'delete':
                            _delete(template);
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'edit', child: Text('Düzenle')),
                        PopupMenuItem(
                          value: 'add_sub',
                          enabled: template.subTemplates.length < TaskSubTemplate.limit,
                          child: const Text('Alt şablon ekle'),
                        ),
                        PopupMenuItem(
                          value: 'copy',
                          enabled: !atLimit,
                          child: const Text('Kopyala'),
                        ),
                        const PopupMenuItem(value: 'delete', child: Text('Sil')),
                      ],
                    ),
                  ),
                  if (template.subTemplates.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(56, 0, 16, 8),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final sub in template.subTemplates)
                            ActionChip(
                              avatar: CircleAvatar(
                                radius: 5,
                                backgroundColor: sub.color == null
                                    ? baseColor
                                    : parseHexColor(sub.color),
                              ),
                              label: Text(
                                [sub.title, ?sub.location, ?sub.instructor].join(' · '),
                              ),
                              onPressed: _busy ? null : () => _editSubTemplate(template, sub),
                            ),
                        ],
                      ),
                    ),
                ],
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

String _copyTitle(String original) {
  const suffix = ' (kopya)';
  final candidate = '$original$suffix';
  if (candidate.runes.length <= 60) return candidate;
  final maxBase = 60 - suffix.runes.length;
  return '${String.fromCharCodes(original.runes.take(maxBase))}$suffix';
}

class _TemplateDialog extends StatefulWidget {
  const _TemplateDialog({
    required this.calendars,
    required this.template,
    this.isCopy = false,
  });

  final List<CalendarLayer> calendars;
  final TaskTemplate? template;
  final bool isCopy;

  @override
  State<_TemplateDialog> createState() => _TemplateDialogState();
}

class _TemplateDialogState extends State<_TemplateDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _description;
  late final TextEditingController _location;
  late final TextEditingController _instructor;
  late String _title;
  late int _duration;
  late int _customDuration;
  late int _reminder;
  late int? _customReminder;
  String? _calendarId;
  String? _color;
  TimeOfDay? _time;
  late List<TaskSubTemplate> _subTemplates;

  CalendarLayer? get _selectedCalendar {
    for (final c in widget.calendars) {
      if (c.id == _calendarId) return c;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final template = widget.template;
    _title = template?.title ?? '';
    _description = TextEditingController(text: template?.description ?? '');
    _location = TextEditingController(text: template?.location ?? '');
    _instructor = TextEditingController(text: template?.instructor ?? '');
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
    _subTemplates = List<TaskSubTemplate>.of(template?.subTemplates ?? const []);
  }

  @override
  void dispose() {
    _description.dispose();
    _location.dispose();
    _instructor.dispose();
    super.dispose();
  }

  String? get _formattedTime {
    final time = _time;
    if (time == null) return null;
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  int get _effectiveDuration => _duration == _custom ? _customDuration : _duration;

  int? get _effectiveReminder => switch (_reminder) {
    _noReminder => null,
    _custom => _customReminder,
    _ => _reminder,
  };

  TaskTemplate _draftAsParent() => TaskTemplate(
    id: widget.template?.id ?? 'draft',
    title: _title,
    durationMinutes: _effectiveDuration.clamp(5, 1440),
    calendarId: _calendarId ?? '',
    color: _color,
    reminderMinutesBefore: _effectiveReminder,
    defaultStartTime: _formattedTime,
    description: _description.text.trim().isEmpty ? null : _description.text.trim(),
    location: _location.text.trim().isEmpty ? null : _location.text.trim(),
    instructor: _instructor.text.trim().isEmpty ? null : _instructor.text.trim(),
    subTemplates: _subTemplates,
  );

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

  Future<void> _openSubDialog({TaskSubTemplate? sub, bool isCopy = false}) async {
    final kind = _selectedCalendar?.kind ?? 'personal';
    final result = await showDialog<TaskSubTemplate>(
      context: context,
      builder: (_) => _SubTemplateDialog(
        parent: _draftAsParent(),
        calendarKind: kind,
        subTemplate: sub,
        isCopy: isCopy,
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (sub != null && !isCopy) {
        final index = _subTemplates.indexWhere((s) => s.id == sub.id);
        if (index >= 0) {
          _subTemplates[index] = result;
        } else {
          _subTemplates.add(result);
        }
      } else {
        _subTemplates.add(result);
      }
    });
  }

  void _save() {
    final form = _form.currentState!;
    if (!form.validate()) return;
    form.save();
    final kind = _selectedCalendar?.kind;
    String? opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    Navigator.of(context).pop(
      TaskTemplateInput(
        title: _title,
        durationMinutes: _effectiveDuration,
        calendarId: _calendarId!,
        color: _color,
        description: opt(_description),
        location: kind == 'personal' ? null : opt(_location),
        instructor: kind == 'course' ? opt(_instructor) : null,
        reminderMinutesBefore: _effectiveReminder,
        defaultStartTime: _formattedTime,
        subTemplates: [
          for (final sub in _subTemplates)
            TaskSubTemplate(
              id: sub.id,
              title: sub.title,
              durationMinutes: sub.durationMinutes,
              color: sub.color,
              description: sub.description,
              location: kind == 'personal' ? null : sub.location,
              instructor: kind == 'course' ? sub.instructor : null,
              reminderMinutesBefore: sub.reminderMinutesBefore,
              defaultStartTime: sub.defaultStartTime,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final originalColor = widget.template?.color;
    final kind = _selectedCalendar?.kind;
    final dialogTitle = widget.isCopy
        ? 'Şablonu kopyala'
        : (widget.template == null ? 'Yeni şablon' : 'Şablonu düzenle');

    return AlertDialog(
      title: Text(dialogTitle),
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
                onChanged: (value) => _title = value,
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
              if (kind != null && kind != 'personal') ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _location,
                  decoration: const InputDecoration(labelText: 'Yer (isteğe bağlı)'),
                ),
                if (kind == 'course') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _instructor,
                    decoration: const InputDecoration(labelText: 'Hoca (isteğe bağlı)'),
                  ),
                ],
              ],
              const SizedBox(height: 8),
              TextField(
                controller: _description,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Açıklama (isteğe bağlı)'),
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
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Alt şablonlar (${_subTemplates.length}/${TaskSubTemplate.limit})',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _subTemplates.length >= TaskSubTemplate.limit
                        ? null
                        : () => _openSubDialog(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Alt şablon ekle'),
                  ),
                ],
              ),
              if (_subTemplates.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'İstersen bu şablonun altına farklı seçenekler (ör. dersler, hocalar, yerler) ekleyebilirsin.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              for (final sub in _subTemplates)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.circle,
                    size: 12,
                    color: parseHexColor(sub.color ?? _color ?? _selectedCalendar?.color),
                  ),
                  title: Text(sub.title),
                  subtitle: Text(
                    [
                      '${sub.durationMinutes} dk',
                      ?sub.defaultStartTime,
                      ?sub.location,
                      ?sub.instructor,
                    ].join(' · '),
                  ),
                  onTap: () => _openSubDialog(sub: sub),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Alt şablonu kopyala',
                        icon: const Icon(Icons.copy_outlined, size: 18),
                        onPressed: _subTemplates.length >= TaskSubTemplate.limit
                            ? null
                            : () => _openSubDialog(sub: sub, isCopy: true),
                      ),
                      IconButton(
                        tooltip: 'Alt şablonu sil',
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () =>
                            setState(() => _subTemplates.removeWhere((s) => s.id == sub.id)),
                      ),
                    ],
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

class _SubTemplateDialog extends StatefulWidget {
  const _SubTemplateDialog({
    required this.parent,
    required this.calendarKind,
    this.subTemplate,
    this.isCopy = false,
  });

  final TaskTemplate parent;
  final String calendarKind;
  final TaskSubTemplate? subTemplate;
  final bool isCopy;

  @override
  State<_SubTemplateDialog> createState() => _SubTemplateDialogState();
}

class _SubTemplateDialogState extends State<_SubTemplateDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _description;
  late final TextEditingController _location;
  late final TextEditingController _instructor;
  late String _title;
  late int _duration;
  late int _customDuration;
  late int _reminder;
  late int? _customReminder;
  String? _color;
  TimeOfDay? _time;

  @override
  void initState() {
    super.initState();
    final sub = widget.subTemplate;
    final parent = widget.parent;
    _title = sub == null ? '' : (widget.isCopy ? _copyTitle(sub.title) : sub.title);
    _description = TextEditingController(text: sub?.description ?? parent.description ?? '');
    _location = TextEditingController(text: sub?.location ?? parent.location ?? '');
    _instructor = TextEditingController(text: sub?.instructor ?? parent.instructor ?? '');
    _customDuration = sub?.durationMinutes ?? parent.durationMinutes;
    _duration = _presets.contains(_customDuration) ? _customDuration : _custom;
    _customReminder = sub != null ? sub.reminderMinutesBefore : parent.reminderMinutesBefore;
    final reminder = _customReminder ?? _noReminder;
    _reminder = _reminders.containsKey(reminder) ? reminder : _custom;
    _color = sub?.color;
    final startStr = sub?.defaultStartTime ?? parent.defaultStartTime;
    if (startStr != null) {
      _time = TimeOfDay(
        hour: int.parse(startStr.substring(0, 2)),
        minute: int.parse(startStr.substring(3, 5)),
      );
    }
  }

  @override
  void dispose() {
    _description.dispose();
    _location.dispose();
    _instructor.dispose();
    super.dispose();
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
    String? opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final existingId = widget.subTemplate?.id;
    Navigator.of(context).pop(
      TaskSubTemplate(
        id: (existingId != null && !widget.isCopy)
            ? existingId
            : 'sub-${DateTime.now().microsecondsSinceEpoch}',
        title: _title,
        durationMinutes: _duration == _custom ? _customDuration : _duration,
        color: _color,
        description: opt(_description),
        location: widget.calendarKind == 'personal' ? null : opt(_location),
        instructor: widget.calendarKind == 'course' ? opt(_instructor) : null,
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
    final originalColor = widget.subTemplate?.color;
    final dialogTitle = widget.isCopy
        ? 'Alt şablonu kopyala'
        : (widget.subTemplate == null ? 'Yeni alt şablon' : 'Alt şablonu düzenle');

    return AlertDialog(
      title: Text(dialogTitle),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                initialValue: _title,
                decoration: const InputDecoration(labelText: 'Alt şablon başlığı'),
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
              if (widget.calendarKind != 'personal') ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _location,
                  decoration: const InputDecoration(labelText: 'Yer (isteğe bağlı)'),
                ),
                if (widget.calendarKind == 'course') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _instructor,
                    decoration: const InputDecoration(labelText: 'Hoca (isteğe bağlı)'),
                  ),
                ],
              ],
              const SizedBox(height: 8),
              TextField(
                controller: _description,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Açıklama (isteğe bağlı)'),
              ),
              const SizedBox(height: 12),
              Text('Renk', style: Theme.of(context).textTheme.labelLarge),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Üst şablon'),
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
        FilledButton(onPressed: _save, child: const Text('Kaydet')),
      ],
    );
  }
}
