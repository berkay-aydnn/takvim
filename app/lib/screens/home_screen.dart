import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takvim_core/takvim_core.dart' show SnapshotFormatException;

import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../services/api_exceptions.dart';
import '../services/local_calendar_api.dart';
import '../state/calendar_controller.dart';
import '../state/theme_controller.dart';
import '../utils/colors.dart';
import '../utils/dates.dart';
import '../widgets/occurrence_sheet.dart';
import '../widgets/tally_view.dart';
import '../widgets/time_grid.dart';
import 'task_form_screen.dart';
import 'templates_screen.dart';

enum _View { grid, tally }

enum _DataAction { export, import }

enum _ImportChoice { backup, replace }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller, required this.theme});

  final CalendarController controller;
  final ThemeController theme;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _grid = GlobalKey<TimeGridState>();
  DateTime? _firstDay;
  _View _view = _View.grid;
  late DateTime _tallyWeek = startOfWeek(controller.now);
  TaskTemplate? _stamp;
  TaskSubTemplate? _stampSub;
  double _zoom = 1.0;
  bool _busy = false;

  CalendarController get controller => widget.controller;

  TaskTemplate? get _activeStamp {
    final stamp = _stamp;
    if (stamp == null) return null;
    final sub = _stampSub;
    return sub == null ? stamp : stamp.resolveSubTemplate(sub);
  }

  @override
  void initState() {
    super.initState();
    controller.start();
  }

  void _showError(Object e) {
    if (!mounted) return;
    final message = e is ApiException ? e.message : 'Beklenmeyen bir hata oluştu.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openForm(TaskFormArgs args) async {
    final savedStart = await Navigator.of(context).push<DateTime>(
      MaterialPageRoute(
        builder: (_) => TaskFormScreen(controller: controller, args: args),
      ),
    );
    if (savedStart == null) return;
    await controller.refresh();
    _grid.currentState?.reveal(savedStart);
  }

  void _createAtNextHour() {
    final now = controller.now;
    final hour = (now.hour + 1).clamp(0, 23);
    _openForm(TaskFormArgs.create(DateTime(now.year, now.month, now.day, hour)));
  }

  void _onTapSlot(DateTime start) {
    if (controller.calendars.isEmpty || _busy) return;
    final stamp = _activeStamp;
    if (stamp != null) {
      _addFromTemplate(stamp, start);
    } else {
      _openForm(TaskFormArgs.create(start));
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manageData(LocalCalendarApi api, _DataAction action) => _guard(() async {
    try {
      switch (action) {
        case _DataAction.export:
          await _exportData(api);
        case _DataAction.import:
          await _importData(api);
      }
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
        action == _DataAction.export
            ? 'Takvim dosyası kaydedilemedi.'
            : 'Takvim dosyası okunamadı veya içe aktarılamadı.',
      );
    }
  });

  Future<bool> _exportData(LocalCalendarApi api) async {
    final date = DateFormat('yyyy-MM-dd', 'en').format(controller.now);
    final json = const JsonEncoder.withIndent('  ').convert(api.exportSnapshot());
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Takvimi dışa aktar',
      fileName: 'takvim-$date.json',
      mimeType: 'application/json',
      bytes: utf8.encode('$json\n'),
    );
    if (uri == null) return false;
    final path = uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kaydedildi: $path')));
    }
    return true;
  }

  Future<void> _importData(LocalCalendarApi api) async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Takvim dosyasını seç',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (files.isEmpty || !mounted) return;
    final choice = await showDialog<_ImportChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Takvimi içe aktar'),
        content: const Text(
          'Mevcut planın tamamen bu dosyayla değiştirilecek. Önce dışa aktarmak ister misin?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('İptal')),
          TextButton(
            onPressed: () => Navigator.pop(context, _ImportChoice.backup),
            child: const Text('Dışa aktar sonra devam'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _ImportChoice.replace),
            child: const Text('Değiştir'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;

    final String json;
    try {
      json = utf8.decode(await files.single.readAsBytes());
    } on FormatException {
      throw const ApiException('İçe aktarılamadı. Takvim dosyası UTF-8 biçiminde olmalı.');
    }
    if (!mounted) return;

    if (choice == _ImportChoice.backup) {
      try {
        if (!await _exportData(api)) return;
      } catch (_) {
        throw const ApiException('Takvim dışa aktarılamadı. İçe aktarma iptal edildi.');
      }
    }
    if (!mounted) return;

    try {
      await api.importSnapshot(json);
    } on SnapshotFormatException catch (error) {
      throw ApiException('İçe aktarılamadı. ${error.message}');
    }

    if (!mounted) return;
    setState(() {
      _stamp = null;
      _stampSub = null;
      controller.hiddenCalendarIds.clear();
    });
    await controller.start();
  }

  Future<void> _addFromTemplate(TaskTemplate template, DateTime start) => _guard(() async {
    await controller.addFromTemplate(template, start);
    _grid.currentState?.reveal(start);
  });

  void _addAtDefaultTime(TaskTemplate template) {
    final parts = template.defaultStartTime!.split(':');
    final day = controller.now;
    _addFromTemplate(
      template,
      DateTime(day.year, day.month, day.day, int.parse(parts[0]), int.parse(parts[1])),
    );
  }

  Future<void> _move(Occurrence occurrence, DateTime newStart) => _guard(() async {
    await controller.moveOccurrence(occurrence, newStart);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '${occurrence.title} → ${formatWeekdayShort(newStart)} ${formatTime(newStart)}',
          ),
          persist: false,
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'Geri al',
            onPressed: () =>
                _guard(() => controller.moveOccurrence(occurrence, occurrence.startAt)),
          ),
        ),
      );
  });

  Future<void> _showDetail(Occurrence occurrence) async {
    if (_busy) return;
    final action = await showModalBottomSheet<OccurrenceAction>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => OccurrenceSheet(controller: controller, occurrence: occurrence),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case ChangedAction():
        await controller.refresh();
      case EditTaskAction(:final task):
        await _openForm(TaskFormArgs.edit(task));
      case EditOccurrenceAction(:final occurrence):
        await _openForm(TaskFormArgs.occurrence(occurrence));
      case CopyTaskAction(:final task, :final occurrence):
        await _openForm(TaskFormArgs.copy(task, occurrence: occurrence));
    }
  }

  Future<void> _openTemplates() async {
    if (_busy) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => TemplatesScreen(controller: controller)));
    final stamp = _stamp;
    if (stamp != null) {
      final fresh = controller.templates.where((t) => t.id == stamp.id).firstOrNull;
      final sub = _stampSub;
      final freshSub = (fresh != null && sub != null)
          ? fresh.subTemplates.where((s) => s.id == sub.id).firstOrNull
          : null;
      setState(() {
        _stamp = fresh;
        _stampSub = freshSub;
      });
    }
  }

  void _setView(_View view) {
    if (view == _view) return;
    setState(() {
      _view = view;
      if (view == _View.tally) {
        _stamp = null;
        _stampSub = null;
        _tallyWeek = startOfWeek(_firstDay ?? controller.now);
      }
    });
    if (view == _View.tally) {
      controller.showRange(_tallyWeek, addDays(_tallyWeek, 7));
    } else {
      _grid.currentState?.reveal(_tallyWeek);
    }
  }

  void _stepTally(int direction) {
    setState(() => _tallyWeek = addDays(_tallyWeek, 7 * direction));
    controller.showRange(_tallyWeek, addDays(_tallyWeek, 7));
  }

  void _tallyToday() {
    setState(() => _tallyWeek = startOfWeek(controller.now));
    controller.showRange(_tallyWeek, addDays(_tallyWeek, 7));
  }

  String get _title {
    if (_view == _View.grid) return formatMonthTitle(_firstDay ?? controller.now);
    final end = addDays(_tallyWeek, 6);
    return end.month == _tallyWeek.month
        ? '${_tallyWeek.day} – ${formatLongDate(end)}'
        : '${_tallyWeek.day} ${formatMonthShort(_tallyWeek)} – ${formatLongDate(end)}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final isGrid = _view == _View.grid;
        final api = controller.api;
        final activeStamp = _activeStamp;
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () {
              if (_stamp != null) {
                setState(() {
                  _stamp = null;
                  _stampSub = null;
                });
              }
            },
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              appBar: AppBar(
                title: Text(_title),
                actions: [
                  IconButton(
                    tooltip: 'Önceki',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => isGrid ? _grid.currentState?.stepPage(-1) : _stepTally(-1),
                  ),
                  TextButton(
                    onPressed: () => isGrid ? _grid.currentState?.goToToday() : _tallyToday(),
                    child: const Text('Bugün'),
                  ),
                  IconButton(
                    tooltip: 'Sonraki',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => isGrid ? _grid.currentState?.stepPage(1) : _stepTally(1),
                  ),
                  IconButton(
                    tooltip: 'Yenile',
                    icon: const Icon(Icons.refresh),
                    onPressed: controller.refresh,
                  ),
                  IconButton(
                    tooltip: 'Şablonlarım',
                    icon: const Icon(Icons.bookmarks_outlined),
                    onPressed: _busy || controller.calendars.isEmpty ? null : _openTemplates,
                  ),
                  if (api is LocalCalendarApi)
                    PopupMenuButton<_DataAction>(
                      tooltip: 'Veri',
                      icon: const Icon(Icons.import_export),
                      enabled: !_busy,
                      onSelected: (action) => _manageData(api, action),
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: _DataAction.export, child: Text('Dışa aktar')),
                        PopupMenuItem(value: _DataAction.import, child: Text('İçe aktar')),
                      ],
                    ),
                  PopupMenuButton<AppTheme>(
                    tooltip: 'Tema',
                    icon: const Icon(Icons.palette_outlined),
                    onSelected: widget.theme.select,
                    itemBuilder: (context) => [
                      for (final t in AppTheme.values)
                        CheckedPopupMenuItem(
                          value: t,
                          checked: widget.theme.theme == t,
                          child: Text(t.label),
                        ),
                    ],
                  ),
                ],
              ),
              floatingActionButton: isGrid
                  ? FloatingActionButton(
                      tooltip: 'Görev ekle',
                      onPressed: _busy || controller.calendars.isEmpty
                          ? null
                          : _createAtNextHour,
                      child: const Icon(Icons.add),
                    )
                  : null,
              body: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SegmentedButton<_View>(
                              segments: const [
                                ButtonSegment(
                                  value: _View.grid,
                                  icon: Icon(Icons.calendar_view_week),
                                  label: Text('Saat tablosu'),
                                ),
                                ButtonSegment(
                                  value: _View.tally,
                                  icon: Icon(Icons.checklist),
                                  label: Text('Çetele'),
                                ),
                              ],
                              selected: {_view},
                              showSelectedIcon: false,
                              onSelectionChanged: (s) => _setView(s.first),
                            ),
                          ),
                        ),
                        if (isGrid) ...[
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'Uzaklaştır',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.zoom_out, size: 20),
                            onPressed: _zoom <= 0.01
                                ? null
                                : () => _grid.currentState?.zoomOut(),
                          ),
                          if (_zoom <= 0.01 || (_zoom - 1.0).abs() > 0.01)
                            Tooltip(
                              message: 'Varsayılan görünüme dön',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _grid.currentState?.resetZoom(),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                  child: Text(
                                    _grid.currentState?.zoomLabel ??
                                        (_zoom <= 0.01 ? 'Ay' : '${(_zoom * 100).round()}%'),
                                    style: Theme.of(context).textTheme.labelSmall,
                                  ),
                                ),
                              ),
                            ),
                          IconButton(
                            tooltip: 'Yakınlaştır',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.zoom_in, size: 20),
                            onPressed: _zoom >= maxZoom - 0.01
                                ? null
                                : () => _grid.currentState?.zoomIn(),
                          ),
                        ],
                      ],
                    ),
                  ),
                  _CalendarFilter(controller: controller),
                  if (isGrid && controller.templates.isNotEmpty)
                    _TemplateBar(
                      controller: controller,
                      selected: _stamp,
                      onSelect: (t) => setState(() {
                        if (_stamp?.id == t.id) {
                          _stamp = null;
                          _stampSub = null;
                        } else {
                          _stamp = t;
                          _stampSub = null;
                        }
                      }),
                      onManage: _openTemplates,
                    ),
                  if (isGrid && _stamp != null && _stamp!.subTemplates.isNotEmpty)
                    _SubTemplateBar(
                      controller: controller,
                      parent: _stamp!,
                      selected: _stampSub,
                      onSelect: (sub) => setState(() => _stampSub = sub),
                    ),
                  if (isGrid && activeStamp != null)
                    _StampBanner(
                      template: activeStamp,
                      onAddDefault: activeStamp.defaultStartTime == null
                          ? null
                          : () => _addAtDefaultTime(activeStamp),
                      onCancel: () => setState(() {
                        _stamp = null;
                        _stampSub = null;
                      }),
                    ),
                  SizedBox(
                    height: 2,
                    child: controller.loading ? const LinearProgressIndicator(minHeight: 2) : null,
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: IndexedStack(
                            index: _view.index,
                            children: [
                              AbsorbPointer(
                                absorbing: _busy,
                                child: TimeGrid(
                                  key: _grid,
                                  controller: controller,
                                  active: isGrid,
                                  stampTemplate: activeStamp,
                                  onTapOccurrence: _showDetail,
                                  onTapSlot: _onTapSlot,
                                  onMoveOccurrence: _move,
                                  onZoomChanged: (zoom) {
                                    if ((zoom - _zoom).abs() > 0.005) {
                                      setState(() => _zoom = zoom);
                                    }
                                  },
                                  onFirstDayChanged: (day) {
                                    if (_firstDay == null || !isSameDay(day, _firstDay!)) {
                                      setState(() => _firstDay = day);
                                    }
                                  },
                                ),
                              ),
                              TallyView(
                                controller: controller,
                                weekStart: _tallyWeek,
                                onTapOccurrence: _showDetail,
                              ),
                            ],
                          ),
                        ),
                        if (controller.error != null)
                          Positioned.fill(
                            child: ColoredBox(
                              color: Theme.of(context).colorScheme.surface,
                              child: _Message(
                                icon: Icons.cloud_off,
                                text: controller.error!,
                                action: FilledButton(
                                  onPressed: controller.start,
                                  child: const Text('Tekrar dene'),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TemplateBar extends StatelessWidget {
  const _TemplateBar({
    required this.controller,
    required this.selected,
    required this.onSelect,
    required this.onManage,
  });

  final CalendarController controller;
  final TaskTemplate? selected;
  final ValueChanged<TaskTemplate> onSelect;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(left: 4, right: 8),
              child: Text(
                'Şablonlar',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          ),
          for (final t in controller.templates)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(
                  [
                    t.title,
                    if (t.defaultStartTime != null) t.defaultStartTime!,
                    if (t.subTemplates.isNotEmpty) '${t.subTemplates.length} alt',
                  ].join(' · '),
                ),
                avatar: CircleAvatar(
                  backgroundColor: parseHexColor(
                    t.color ?? controller.calendarOf(t.calendarId)?.color,
                  ),
                  radius: 6,
                ),
                showCheckmark: false,
                selected: selected?.id == t.id,
                tooltip: '${t.durationMinutes} dk · seç, sonra tabloda bir saate tıkla',
                onSelected: (_) => onSelect(t),
              ),
            ),
          IconButton(
            tooltip: 'Şablonları düzenle',
            icon: const Icon(Icons.edit_outlined, size: 18),
            onPressed: onManage,
          ),
        ],
      ),
    );
  }
}

class _SubTemplateBar extends StatelessWidget {
  const _SubTemplateBar({
    required this.controller,
    required this.parent,
    required this.selected,
    required this.onSelect,
  });

  final CalendarController controller;
  final TaskTemplate parent;
  final TaskSubTemplate? selected;
  final ValueChanged<TaskSubTemplate?> onSelect;

  @override
  Widget build(BuildContext context) {
    final parentColor = parent.color ?? controller.calendarOf(parent.calendarId)?.color;
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(left: 4, right: 8),
              child: Text(
                'Alt şablon',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ChoiceChip(
              label: Text('Genel (${parent.title})'),
              showCheckmark: false,
              selected: selected == null,
              onSelected: (_) => onSelect(null),
            ),
          ),
          for (final sub in parent.subTemplates)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(
                  sub.defaultStartTime == null ? sub.title : '${sub.title} · ${sub.defaultStartTime}',
                ),
                avatar: CircleAvatar(
                  backgroundColor: parseHexColor(sub.color ?? parentColor),
                  radius: 5,
                ),
                showCheckmark: false,
                selected: selected?.id == sub.id,
                tooltip: [
                  '${sub.durationMinutes} dk',
                  ?sub.location,
                  ?sub.instructor,
                ].join(' · '),
                onSelected: (_) => onSelect(selected?.id == sub.id ? null : sub),
              ),
            ),
        ],
      ),
    );
  }
}

class _StampBanner extends StatelessWidget {
  const _StampBanner({required this.template, required this.onAddDefault, required this.onCancel});

  final TaskTemplate template;
  final VoidCallback? onAddDefault;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.touch_app_outlined, size: 18, color: scheme.onSecondaryContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '"${template.title}" seçili: tabloda bir saate tıkla, oraya eklensin.',
              style: TextStyle(color: scheme.onSecondaryContainer),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (onAddDefault != null)
            TextButton(
              onPressed: onAddDefault,
              child: Text('Bugün ${template.defaultStartTime} ekle'),
            ),
          IconButton(tooltip: 'Bitir (Esc)', icon: const Icon(Icons.close), onPressed: onCancel),
        ],
      ),
    );
  }
}

class _CalendarFilter extends StatelessWidget {
  const _CalendarFilter({required this.controller});

  final CalendarController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.calendars.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final c in controller.calendars)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FilterChip(
                label: Text(c.name),
                selected: !controller.hiddenCalendarIds.contains(c.id),
                avatar: CircleAvatar(backgroundColor: parseHexColor(c.color), radius: 6),
                showCheckmark: false,
                onSelected: (_) => controller.toggleCalendar(c.id),
              ),
            ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 40),
        Icon(icon, size: 48, color: color),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: color),
        ),
        if (action != null) ...[const SizedBox(height: 16), Center(child: action)],
      ],
    );
  }
}
