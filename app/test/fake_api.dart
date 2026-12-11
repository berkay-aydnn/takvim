import 'package:takvim_app/models/calendar_layer.dart';
import 'package:takvim_app/models/occurrence.dart';
import 'package:takvim_app/models/task.dart';
import 'package:takvim_app/services/api_exceptions.dart';
import 'package:takvim_app/services/calendar_api.dart';

class FakeCalendarApi implements CalendarApi {
  FakeCalendarApi({this.occurrences = const [], this.failWith});

  List<Occurrence> occurrences;
  ApiException? failWith;
  final calls = <String>[];
  final _templates = <String, Map<String, Object?>>{};
  int _nextTemplateId = 1;

  static const calendars = [
    CalendarLayer(id: 'cal-ders', name: 'Ders', kind: 'course', color: '#5DCAA5'),
    CalendarLayer(id: 'cal-kisisel', name: 'Kişisel', kind: 'personal', color: '#7F77DD'),
  ];

  @override
  Future<List<CalendarLayer>> fetchCalendars() async {
    calls.add('calendars');
    if (failWith != null) throw failWith!;
    return calendars;
  }

  @override
  Future<List<TaskTemplate>> fetchTemplates() async =>
      _templates.values.map(TaskTemplate.fromJson).toList();

  @override
  Future<TaskTemplate> createTemplate(TaskTemplateInput input) async {
    calls.add('createTemplate');
    if (failWith != null) throw failWith!;
    if (_templates.length >= TaskTemplate.limit) throw const TemplateLimitException();
    final id = 'tpl-${_nextTemplateId++}';
    final json = {'id': id, ...input.toJson()};
    _templates[id] = json;
    return TaskTemplate.fromJson(json);
  }

  @override
  Future<TaskTemplate> updateTemplate(String id, Map<String, Object?> patch) async {
    calls.add('updateTemplate:$id');
    if (failWith != null) throw failWith!;
    final current = _templates[id];
    if (current == null) throw const NotFoundException();
    final json = {...current, ...patch, 'id': id};
    final template = TaskTemplate.fromJson(json);
    _templates[id] = json;
    return template;
  }

  @override
  Future<void> reorderTemplates(List<String> ids) async {
    calls.add('reorderTemplates:${ids.join(',')}');
    if (failWith != null) throw failWith!;
    final reordered = {for (final id in ids) id: _templates[id]!};
    _templates
      ..clear()
      ..addAll(reordered);
  }

  @override
  Future<void> deleteTemplate(String id) async {
    calls.add('deleteTemplate:$id');
    if (failWith != null) throw failWith!;
    if (_templates.remove(id) == null) throw const NotFoundException();
  }

  @override
  Future<List<Occurrence>> fetchOccurrences(DateTime from, DateTime to) async {
    calls.add('occurrences');
    return occurrences.where((o) => o.touches(from, to)).toList();
  }

  @override
  Future<Task> fetchTask(String id) async => Task(
    id: id,
    title: 'Görev',
    description: null,
    startAt: DateTime.utc(2026, 12, 1, 6),
    endAt: DateTime.utc(2026, 12, 1, 7),
    timezone: 'Europe/Istanbul',
    status: TaskStatus.todo,
    priority: 'medium',
    calendarId: 'cal-ders',
    color: null,
    location: null,
    instructor: null,
    reminderMinutesBefore: null,
    recurrence: null,
  );

  @override
  Future<Task> createTask(TaskInput input) => throw UnimplementedError();

  @override
  Future<Task> updateTask(String id, Map<String, Object?> patch) async {
    calls.add('update:$id:${patch['status']}');
    return fetchTask(id);
  }

  @override
  Future<void> deleteTask(String id) async => calls.add('delete:$id');

  @override
  Future<void> cancelOccurrence(String taskId, String occurrenceDate) async =>
      calls.add('cancel:$taskId:$occurrenceDate');

  @override
  Future<void> modifyOccurrence(
    String taskId,
    String occurrenceDate,
    Map<String, Object?> overrides,
  ) async => calls.add('modify:$taskId:$occurrenceDate');
}

Occurrence occurrence({
  String taskId = 't1',
  String title = 'Matematik',
  required DateTime start,
  Duration duration = const Duration(hours: 1),
  String calendarId = 'cal-ders',
  bool isRecurring = false,
}) => Occurrence(
  taskId: taskId,
  occurrenceDate:
      '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}',
  startAt: start,
  endAt: start.add(duration),
  title: title,
  status: TaskStatus.todo,
  priority: 'medium',
  description: null,
  calendarId: calendarId,
  color: null,
  location: 'B-204',
  instructor: null,
  reminderMinutesBefore: 15,
  isRecurring: isRecurring,
  isModified: false,
);
