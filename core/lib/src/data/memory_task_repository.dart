import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../api/api_exception.dart';
import '../domain/local_date.dart';
import '../domain/task_validator.dart';
import '../domain/time_format.dart';
import '../domain/timezones.dart';
import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../models/task.dart';
import 'defaults.dart';
import 'task_repository.dart';

part 'file_task_repository.dart';
part 'snapshot.dart';

class MemoryTaskRepository implements TaskRepository {
  MemoryTaskRepository({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final _random = Random();
  List<CalendarLayer> _calendars = defaultCalendars;
  final _tasks = <String, Task>{};
  final _exceptions = <RecurrenceException>[];

  final _templates = {for (final template in defaultTemplates) template.id: template};
  final _templateSortOrders = {
    for (final (index, template) in defaultTemplates.indexed) template.id: index + 1,
  };

  @override
  Future<List<CalendarLayer>> listCalendars() async => _calendars;

  @override
  Future<List<TaskTemplate>> listTemplates() async => _orderedTemplates();

  List<TaskTemplate> _orderedTemplates() => _templates.values.toList()
    ..sort((a, b) {
      final byOrder = (_templateSortOrders[a.id] ?? 0).compareTo(_templateSortOrders[b.id] ?? 0);
      return byOrder == 0 ? a.title.compareTo(b.title) : byOrder;
    });

  @override
  Future<TaskTemplate?> insertTemplate(TaskTemplateDraft draft) async {
    if (_templates.length >= TaskTemplateDraft.limit) return null;

    String id;
    do {
      id = 'tpl-${_uuid()}';
    } while (_templates.containsKey(id));

    final template = TaskTemplate.fromDraft(id, draft);
    _templates[id] = template;
    _templateSortOrders[id] = _templateSortOrders.values.fold(0, max) + 1;
    return template;
  }

  @override
  Future<TaskTemplate?> updateTemplate(
    String id,
    TaskTemplateDraft Function(TaskTemplate) applyPatch,
  ) async {
    final existing = _templates[id];
    if (existing == null) return null;

    final template = TaskTemplate.fromDraft(id, applyPatch(existing));
    _templates[id] = template;
    return template;
  }

  @override
  Future<bool> deleteTemplate(String id) async {
    _templateSortOrders.remove(id);
    return _templates.remove(id) != null;
  }

  @override
  Future<bool> reorderTemplates(List<String> ids) async {
    if (ids.length != _templates.length ||
        ids.toSet().length != ids.length ||
        !ids.every(_templates.containsKey)) {
      return false;
    }
    _templateSortOrders
      ..clear()
      ..addEntries(ids.indexed.map((entry) => MapEntry(entry.$2, entry.$1)));
    return true;
  }

  @override
  Future<List<Task>> listTasks() async =>
      _tasks.values.toList()..sort((a, b) => a.startAt.compareTo(b.startAt));

  @override
  Future<List<Task>> listTasksStartingBefore(DateTime to) async =>
      (await listTasks()).where((t) => t.startAt.isBefore(to)).toList();

  @override
  Future<Task?> findTask(String id) async => _tasks[id];

  @override
  Future<Task> insertTask(TaskDraft draft) async {
    final now = _clock().toUtc();
    final task = Task.fromDraft(draft, id: _uuid(), createdAt: now, updatedAt: now);
    _tasks[task.id] = task;
    return task;
  }

  @override
  Future<Task?> updateTask(String id, TaskDraft draft) async {
    final existing = _tasks[id];
    if (existing == null) return null;
    final task = Task.fromDraft(
      draft,
      id: id,
      createdAt: existing.createdAt,
      updatedAt: _clock().toUtc(),
    );
    _tasks[id] = task;
    if (draft.recurrence == null && existing.recurrence != null) {
      _exceptions.removeWhere((e) => e.taskId == id);
    }
    return task;
  }

  @override
  Future<bool> deleteTask(String id) async {
    _exceptions.removeWhere((e) => e.taskId == id);
    return _tasks.remove(id) != null;
  }

  @override
  Future<List<RecurrenceException>> listExceptions(Iterable<String> taskIds) async {
    final ids = taskIds.toSet();
    return _exceptions.where((e) => ids.contains(e.taskId)).toList()
      ..sort((a, b) => a.occurrenceDate.compareTo(b.occurrenceDate));
  }

  @override
  Future<RecurrenceException> upsertException({
    required String taskId,
    required LocalDate occurrenceDate,
    required String type,
    required OccurrenceOverrides? overrides,
  }) async {
    final task = _tasks[taskId];
    if (task == null) throw const ApiException.notFound('Görev bulunamadı.');
    if (task.recurrence == null) {
      throw const ApiException.validation({
        'occurrenceDate': 'Sadece tekrarlayan görevlerde kullanılabilir',
      }, 'Görev tekrarlamıyor.');
    }
    _exceptions.removeWhere((e) => e.taskId == taskId && e.occurrenceDate == occurrenceDate);
    final exception = RecurrenceException(
      id: _uuid(),
      taskId: taskId,
      occurrenceDate: occurrenceDate,
      type: type,
      overrides: overrides,
    );
    _exceptions.add(exception);
    return exception;
  }

  @override
  Future<bool> deleteException(String taskId, LocalDate occurrenceDate) async {
    final before = _exceptions.length;
    _exceptions.removeWhere((e) => e.taskId == taskId && e.occurrenceDate == occurrenceDate);
    return _exceptions.length != before;
  }

  @override
  Future<void> deleteExceptionsOf(String taskId) async {
    _exceptions.removeWhere((e) => e.taskId == taskId);
  }

  String _uuid() {
    String hex(int length) =>
        List.generate(length, (_) => _random.nextInt(16).toRadixString(16)).join();
    return '${hex(8)}-${hex(4)}-4${hex(3)}-a${hex(3)}-${hex(12)}';
  }
}
