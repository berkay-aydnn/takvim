import 'package:material_ui/material_ui.dart';

import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../models/task.dart';
import '../services/api_exceptions.dart';
import '../state/calendar_controller.dart';
import '../utils/colors.dart';
import '../utils/dates.dart';
import '../utils/recurrence_text.dart';

enum FormMode { create, edit, occurrence }

class TaskFormArgs {
  const TaskFormArgs._(this.mode, {this.start, this.task, this.occurrence});

  factory TaskFormArgs.create(DateTime start) => TaskFormArgs._(FormMode.create, start: start);
  factory TaskFormArgs.edit(Task task) => TaskFormArgs._(FormMode.edit, task: task);
  factory TaskFormArgs.occurrence(Occurrence occurrence) =>
      TaskFormArgs._(FormMode.occurrence, occurrence: occurrence);

  final FormMode mode;
  final DateTime? start;
  final Task? task;
  final Occurrence? occurrence;
}

const _reminderOptions = <(String, int?)>[
  ('Yok', null),
  ('Tam vaktinde', 0),
  ('10 dk', 10),
  ('30 dk', 30),
  ('1 sa', 60),
  ('1 gün', 1440),
];

class TaskFormScreen extends StatefulWidget {
  const TaskFormScreen({super.key, required this.controller, required this.args});

  final CalendarController controller;
  final TaskFormArgs args;

  @override
  State<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends State<TaskFormScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _location = TextEditingController();
  final _instructor = TextEditingController();

  late DateTime _date;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  late String _calendarId;
  String? _color;
  int? _reminder;
  Frequency? _frequency;
  int _interval = 1;
  Set<String> _weekdays = {};
  String? _until;
  String? _templateId;

  Map<String, String> _errors = {};
  bool _saving = false;

  FormMode get mode => widget.args.mode;
  bool get limited => mode == FormMode.occurrence;
  List<CalendarLayer> get calendars => widget.controller.calendars;
  CalendarLayer? get selectedCalendar => widget.controller.calendarOf(_calendarId);
  bool get endsNextDay => _minutes(_endTime) < _minutes(_startTime);

  @override
  void initState() {
    super.initState();
    final args = widget.args;
    final defaultCalendar = calendars
        .firstWhere((c) => c.isPersonal, orElse: () => calendars.first)
        .id;

    DateTime start;
    DateTime end;
    switch (mode) {
      case FormMode.create:
        start = args.start!;
        end = start.add(const Duration(hours: 1));
        _calendarId = defaultCalendar;
        _reminder = 30;
      case FormMode.edit:
        final t = args.task!;
        start = t.startAt.toLocal();
        end = t.endAt.toLocal();
        _title.text = t.title;
        _description.text = t.description ?? '';
        _location.text = t.location ?? '';
        _instructor.text = t.instructor ?? '';
        _calendarId = t.calendarId;
        _color = t.color;
        _reminder = t.reminderMinutesBefore;
        final r = t.recurrence;
        if (r != null) {
          _frequency = r.frequency;
          _interval = r.interval;
          _weekdays = {...?r.byWeekday};
          _until = r.until;
        }
      case FormMode.occurrence:
        final o = args.occurrence!;
        start = o.startAt;
        end = o.endAt;
        _title.text = o.title;
        _calendarId = o.calendarId;
        _color = o.color;
        _reminder = o.reminderMinutesBefore;
    }
    _date = startOfDay(start);
    _startTime = TimeOfDay.fromDateTime(start);
    _endTime = TimeOfDay.fromDateTime(end);
    if (_weekdays.isEmpty) _weekdays = {weekdayCodeOf(start)};
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _location.dispose();
    _instructor.dispose();
    super.dispose();
  }

  int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

  DateTime _combine(DateTime day, TimeOfDay time) =>
      DateTime(day.year, day.month, day.day, time.hour, time.minute);

  (DateTime, DateTime) _times() {
    final start = _combine(_date, _startTime);
    final end = _combine(endsNextDay ? addDays(_date, 1) : _date, _endTime);
    return (start, end);
  }

  void _applyTemplate(TaskTemplate t) {
    setState(() {
      _templateId = t.id;
      _title.text = t.title;
      _calendarId = t.calendarId;
      _color = t.color;
      _reminder = t.reminderMinutesBefore;
      _endTime = TimeOfDay.fromDateTime(
        _combine(_date, _startTime).add(Duration(minutes: t.durationMinutes)),
      );
      _errors = {};
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? _startTime : _endTime,
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
      _errors.remove('endTime');
    });
  }

  Future<void> _pickUntil() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _until != null ? parseDateKey(_until!) : addDays(_date, 90),
      firstDate: _date,
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _until = dateKey(picked));
  }

  Recurrence? _buildRecurrence() {
    final frequency = _frequency;
    if (frequency == null) return null;
    return Recurrence(
      frequency: frequency,
      interval: _interval,
      byWeekday: frequency == Frequency.weekly
          ? weekdayCodes.where(_weekdays.contains).toList()
          : null,
      until: _until,
    );
  }

  TaskInput _buildInput() {
    final (start, end) = _times();
    final kind = selectedCalendar?.kind;
    String? text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    return TaskInput(
      title: _title.text.trim(),
      description: text(_description),
      startAt: start,
      endAt: end,
      timezone: widget.args.task?.timezone ?? widget.controller.reminders.timezone,
      calendarId: _calendarId,
      color: _color,
      location: kind == 'personal' ? null : text(_location),
      instructor: kind == 'course' ? text(_instructor) : null,
      reminderMinutesBefore: _reminder,
      recurrence: _buildRecurrence(),
    );
  }

  Future<void> _save() async {
    if (_minutes(_startTime) == _minutes(_endTime)) {
      setState(() => _errors = {'endTime': 'Bitiş, başlangıçla aynı olamaz'});
      return;
    }
    setState(() {
      _saving = true;
      _errors = {};
    });
    final api = widget.controller.api;
    try {
      DateTime savedStart;
      switch (mode) {
        case FormMode.create:
          savedStart = (await api.createTask(_buildInput())).startAt.toLocal();
        case FormMode.edit:
          final patch = _buildInput().toJson();
          savedStart = (await api.updateTask(widget.args.task!.id, patch)).startAt.toLocal();
        case FormMode.occurrence:
          final o = widget.args.occurrence!;
          final (start, end) = _times();
          await api.modifyOccurrence(o.taskId, o.occurrenceDate, {
            'title': _title.text.trim(),
            'startAt': start.toUtc().toIso8601String(),
            'endAt': end.toUtc().toIso8601String(),
            'status': o.status.value,
          });
          savedStart = start;
      }
      if (mounted) Navigator.of(context).pop(savedStart);
    } on ValidationException catch (e) {
      final f = e.fields;
      setState(
        () => _errors = {
          if (f['title'] != null) 'title': f['title']!,
          if (f['endAt'] != null || f['startAt'] != null) 'endTime': (f['endAt'] ?? f['startAt'])!,
          if (f['reminderMinutesBefore'] != null) 'reminder': f['reminderMinutesBefore']!,
          if (f['recurrence'] != null) 'recurrence': f['recurrence']!,
          if (f['until'] != null) 'recurrence': f['until']!,
          if (f['occurrenceDate'] != null) 'form': f['occurrenceDate']!,
          if (f.isEmpty) 'form': e.message,
        },
      );
    } on ApiException catch (e) {
      setState(() => _errors = {'form': e.message});
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String get _heading => switch (mode) {
    FormMode.create => 'Yeni görev',
    FormMode.edit => widget.args.task!.recurrence != null ? 'Tüm seriyi düzenle' : 'Görevi düzenle',
    FormMode.occurrence => 'Sadece bu günü düzenle',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final kind = selectedCalendar?.kind;

    return Scaffold(
      appBar: AppBar(
        title: Text(_heading),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Kaydediliyor…' : 'Kaydet'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (limited)
            const _Hint(
              'Sadece bu günün başlığı ve saati değişir. Serinin geri kalanı aynı kalır.',
            ),
          if (mode == FormMode.edit && widget.args.task!.recurrence != null)
            const _Hint('Değişiklik serinin tüm günlerine uygulanır. "Gün", serinin ilk günüdür.'),
          if (mode == FormMode.create && widget.controller.templates.isNotEmpty) ...[
            const _Label('Hazır şablon (isteğe bağlı)'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final t in widget.controller.templates)
                  ChoiceChip(
                    label: Text(t.title),
                    selected: _templateId == t.id,
                    onSelected: (_) => _applyTemplate(t),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _title,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Başlık',
              errorText: _errors['title'],
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_errors.containsKey('title')) setState(() => _errors.remove('title'));
            },
          ),
          if (!limited) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _description,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Açıklama',
                border: OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: _PickerField(label: 'Gün', value: formatLongDate(_date), onTap: _pickDate),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: _PickerField(
                  label: 'Başlangıç',
                  value: _startTime.format(context),
                  onTap: () => _pickTime(start: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: _PickerField(
                  label: endsNextDay ? 'Bitiş (ertesi gün)' : 'Bitiş',
                  value: _endTime.format(context),
                  onTap: () => _pickTime(start: false),
                ),
              ),
            ],
          ),
          if (_errors['endTime'] != null) _ErrorText(_errors['endTime']!),
          if (!limited) ...[
            const SizedBox(height: 16),
            const _Label('Tekrar'),
            SegmentedButton<Frequency?>(
              segments: const [
                ButtonSegment(value: null, label: Text('Yok')),
                ButtonSegment(value: Frequency.daily, label: Text('Gün')),
                ButtonSegment(value: Frequency.weekly, label: Text('Hafta')),
                ButtonSegment(value: Frequency.monthly, label: Text('Ay')),
              ],
              selected: {_frequency},
              showSelectedIcon: false,
              onSelectionChanged: (value) => setState(() {
                _frequency = value.first;
                _errors.remove('recurrence');
              }),
            ),
            if (_frequency != null) _recurrenceDetails(scheme),
            const SizedBox(height: 16),
            const _Label('Takvim'),
            Wrap(
              spacing: 8,
              children: [
                for (final c in calendars)
                  ChoiceChip(
                    label: Text(c.name),
                    selected: _calendarId == c.id,
                    selectedColor: parseHexColor(c.color),
                    labelStyle: _calendarId == c.id
                        ? TextStyle(color: readableOn(parseHexColor(c.color)))
                        : null,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _calendarId = c.id),
                  ),
              ],
            ),
            if (kind != 'personal') ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _location,
                      decoration: const InputDecoration(
                        labelText: 'Yer',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  if (kind == 'course') ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _instructor,
                        decoration: const InputDecoration(
                          labelText: 'Hoca',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 16),
            const _Label('Renk'),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _Swatch(
                  color: parseHexColor(selectedCalendar?.color),
                  selected: _color == null,
                  tooltip: 'Takvimin rengi',
                  onTap: () => setState(() => _color = null),
                ),
                for (final hex in palette)
                  _Swatch(
                    color: parseHexColor(hex),
                    selected: _color == hex,
                    tooltip: hex,
                    onTap: () => setState(() => _color = hex),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const _Label('Hatırlatıcı'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (label, value) in _reminderOptions)
                  ChoiceChip(
                    label: Text(label),
                    selected: _reminder == value,
                    onSelected: (_) => setState(() => _reminder = value),
                  ),
              ],
            ),
            if (_errors['reminder'] != null) _ErrorText(_errors['reminder']!),
          ],
          if (_errors['form'] != null) ...[
            const SizedBox(height: 12),
            _ErrorText(_errors['form']!),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_saving ? 'Kaydediliyor…' : 'Kaydet'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _recurrenceDetails(ColorScheme scheme) {
    final unit = switch (_frequency!) {
      Frequency.daily => 'günde',
      Frequency.weekly => 'haftada',
      Frequency.monthly => 'ayda',
    };
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: _interval > 1 ? () => setState(() => _interval--) : null,
                icon: const Icon(Icons.remove),
              ),
              Text('$_interval $unit bir'),
              IconButton(
                onPressed: _interval < 99 ? () => setState(() => _interval++) : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (_frequency == Frequency.weekly)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final code in weekdayCodes)
                  FilterChip(
                    label: Text(weekdayShortName(code)),
                    selected: _weekdays.contains(code),
                    showCheckmark: false,
                    onSelected: (on) => setState(() {
                      on ? _weekdays.add(code) : _weekdays.remove(code);
                      _errors.remove('recurrence');
                    }),
                  ),
              ],
            ),
          if (_frequency == Frequency.monthly)
            Text(
              'Her ay, ayın ${_date.day}. günü. O gün olmayan aylarda (ör. 31 Şubat) atlanır.',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Bitiş tarihi'),
            subtitle: _until == null ? null : Text(formatLongDate(parseDateKey(_until!))),
            value: _until != null,
            onChanged: (on) {
              if (on) {
                _pickUntil();
              } else {
                setState(() => _until = null);
              }
            },
          ),
          if (_errors['recurrence'] != null) _ErrorText(_errors['recurrence']!),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.labelLarge),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13)),
  );
}

class _PickerField extends StatelessWidget {
  const _PickerField({required this.label, required this.value, required this.onTap});

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(4),
    child: InputDecorator(
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.tooltip,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: selected
              ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3)
              : null,
        ),
      ),
    ),
  );
}
