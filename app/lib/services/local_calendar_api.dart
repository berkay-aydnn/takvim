import 'dart:io';

import 'package:takvim_core/takvim_core.dart' as core;

import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../models/task.dart';
import 'api_exceptions.dart';
import 'calendar_api.dart';

class LocalCalendarApi implements CalendarApi {
  LocalCalendarApi(core.FileTaskRepository repository)
    : _repository = repository,
      _service = core.TaskService(repository);

  final core.FileTaskRepository _repository;
  final core.TaskService _service;

  Map<String, Object?> exportSnapshot() => _repository.exportSnapshot();

  Future<void> importSnapshot(Object? json) => _run(() => _repository.importSnapshot(json));

  @override
  Future<List<CalendarLayer>> fetchCalendars() => _run(() async {
    final calendars = await _service.calendars();
    return calendars.map((calendar) => CalendarLayer.fromJson(calendar.toJson())).toList();
  });

  @override
  Future<List<TaskTemplate>> fetchTemplates() => _run(() async {
    final templates = await _service.templates();
    return templates.map((template) => TaskTemplate.fromJson(template.toJson())).toList();
  });

  @override
  Future<TaskTemplate> createTemplate(TaskTemplateInput input) => _run(() async {
    final template = await _service.createTemplate(input.toJson());
    return TaskTemplate.fromJson(template.toJson());
  });

  @override
  Future<TaskTemplate> updateTemplate(String id, Map<String, Object?> patch) => _run(() async {
    final template = await _service.updateTemplate(id, patch);
    return TaskTemplate.fromJson(template.toJson());
  });

  @override
  Future<void> deleteTemplate(String id) => _run(() => _service.deleteTemplate(id));

  @override
  Future<void> reorderTemplates(List<String> ids) => _run(() => _service.reorderTemplates(ids));

  @override
  Future<List<Occurrence>> fetchOccurrences(DateTime from, DateTime to) => _run(() async {
    final occurrences = await _service.occurrences(
      from.toUtc().toIso8601String(),
      to.toUtc().toIso8601String(),
    );
    return occurrences.map((occurrence) => Occurrence.fromJson(occurrence.toJson())).toList();
  });

  @override
  Future<Task> fetchTask(String id) => _run(() async {
    final task = await _service.task(id);
    return Task.fromJson(task.toJson());
  });

  @override
  Future<Task> createTask(TaskInput input) => _run(() async {
    final task = await _service.create(input.toJson());
    return Task.fromJson(task.toJson());
  });

  @override
  Future<Task> updateTask(String id, Map<String, Object?> patch) => _run(() async {
    final task = await _service.update(id, patch);
    return Task.fromJson(task.toJson());
  });

  @override
  Future<void> deleteTask(String id) => _run(() => _service.delete(id));

  @override
  Future<void> cancelOccurrence(String taskId, String occurrenceDate) => _run(() async {
    await _service.addException(taskId, {
      'occurrenceDate': occurrenceDate,
      'type': 'cancelled',
    });
  });

  @override
  Future<void> modifyOccurrence(
    String taskId,
    String occurrenceDate,
    Map<String, Object?> overrides,
  ) => _run(() async {
    await _service.addException(taskId, {
      'occurrenceDate': occurrenceDate,
      'type': 'modified',
      'overrides': overrides,
    });
  });

  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on core.ApiException catch (error) {
      throw switch ((error.statusCode, error.code)) {
        (400, 'validation_failed') => ValidationException(
          error.message,
          error.fields ?? const {},
        ),
        (404, _) => NotFoundException(error.message),
        (409, 'template_limit') => const TemplateLimitException(),
        _ => ApiException(error.message),
      };
    } on FileSystemException {
      throw const ApiException('Takvim verisi diske kaydedilemedi.');
    }
  }
}
