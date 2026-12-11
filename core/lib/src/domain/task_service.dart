import '../api/api_exception.dart';
import '../data/task_repository.dart';
import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../models/task.dart';
import 'local_date.dart';
import 'recurrence_engine.dart';
import 'task_validator.dart';
import 'time_format.dart';

final _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

class TaskService {
  TaskService(this._repository, {RecurrenceEngine engine = const RecurrenceEngine()})
    : _engine = engine;

  static const maxRangeDays = 62;

  final TaskRepository _repository;
  final RecurrenceEngine _engine;

  Future<List<CalendarLayer>> calendars() => _repository.listCalendars();

  Future<List<TaskTemplate>> templates() => _repository.listTemplates();

  static const invalidTemplateOrder = ApiException.validation({
    'ids': 'Mevcut şablon kimliklerinin tamamı birer kez gönderilmeli',
  });

  Future<void> reorderTemplates(List<String> ids) async {
    if (!await _repository.reorderTemplates(List<String>.of(ids))) {
      throw invalidTemplateOrder;
    }
  }

  Future<TaskTemplate> createTemplate(Map<String, Object?> body) async {
    final draft = (await _validator()).parseTemplateDraft(body);
    final template = await _repository.insertTemplate(draft);
    if (template == null) {
      throw const ApiException(409, 'template_limit', 'En fazla 10 şablon oluşturabilirsin.');
    }
    return template;
  }

  Future<TaskTemplate> updateTemplate(String id, Map<String, Object?> patch) async {
    final validator = await _validator();
    final template = await _repository.updateTemplate(
      id,
      (existing) => validator.parseTemplateDraft({...existing.toJson(), ...patch}),
    );
    if (template == null) throw const ApiException.notFound('Şablon bulunamadı.');
    return template;
  }

  Future<void> deleteTemplate(String id) async {
    if (!await _repository.deleteTemplate(id)) {
      throw const ApiException.notFound('Şablon bulunamadı.');
    }
  }

  Future<List<Task>> tasks() => _repository.listTasks();

  Future<Task> task(String id) async {
    final found = _isUuid(id) ? await _repository.findTask(id) : null;
    if (found == null) throw const ApiException.notFound('Görev bulunamadı.');
    return found;
  }

  Future<Task> create(Map<String, Object?> body) async {
    final draft = (await _validator()).parseDraft({
      ...body,
      'status': body['status'] ?? TaskStatus.todo,
      'priority': body['priority'] ?? TaskPriority.medium,
    });
    return _repository.insertTask(draft);
  }

  Future<Task> update(String id, Map<String, Object?> patch) async {
    final existing = await task(id);
    final merged = {...existing.toJson(), ...patch};
    final draft = (await _validator()).parseDraft(merged);
    final updated = await _repository.updateTask(id, draft);
    if (updated == null) throw const ApiException.notFound('Görev bulunamadı.');
    return updated;
  }

  Future<void> delete(String id) async {
    final deleted = _isUuid(id) && await _repository.deleteTask(id);
    if (!deleted) throw const ApiException.notFound('Görev bulunamadı.');
  }

  Future<List<Occurrence>> occurrences(String? fromText, String? toText) async {
    final from = parseInstant(fromText);
    final to = parseInstant(toText);
    if (from == null || to == null) {
      throw const ApiException.badRequest(
        'from ve to parametreleri ISO 8601 biçiminde (ör. 2026-12-01T00:00:00Z) gönderilmeli.',
      );
    }
    if (!to.isAfter(from)) {
      throw const ApiException.badRequest('to, from değerinden sonra olmalı.');
    }
    if (to.difference(from) > const Duration(days: maxRangeDays)) {
      throw const ApiException.badRequest('Aralık en fazla $maxRangeDays gün olabilir.');
    }

    final candidates = await _repository.listTasksStartingBefore(to);
    final recurringIds = [
      for (final t in candidates)
        if (t.recurrence != null) t.id,
    ];
    final exceptions = recurringIds.isEmpty
        ? const <RecurrenceException>[]
        : await _repository.listExceptions(recurringIds);

    final result = <Occurrence>[];
    for (final t in candidates) {
      final own = [
        for (final e in exceptions)
          if (e.taskId == t.id) e,
      ];
      result.addAll(_engine.expand(t, own, from, to));
    }
    result.sort((a, b) {
      final byStart = a.startAt.compareTo(b.startAt);
      return byStart != 0 ? byStart : a.title.compareTo(b.title);
    });
    return result;
  }

  Future<List<RecurrenceException>> exceptions(String taskId) async {
    final t = await task(taskId);
    return _repository.listExceptions([t.id]);
  }

  Future<RecurrenceException> addException(String taskId, Map<String, Object?> body) async {
    final t = await task(taskId);
    final errors = <String, String>{};

    if (t.recurrence == null) {
      throw const ApiException.validation({
        'occurrenceDate': 'Sadece tekrarlayan görevlerde kullanılabilir',
      }, 'Görev tekrarlamıyor.');
    }

    final rawDate = body['occurrenceDate'];
    final date = rawDate is String ? LocalDate.tryParse(rawDate) : null;
    if (date == null) errors['occurrenceDate'] = 'Tarih YYYY-AA-GG biçiminde olmalı';

    final type = body['type'];
    if (type is! String || !ExceptionType.all.contains(type)) {
      errors['type'] = 'type, cancelled veya modified olmalı';
    }

    final overrides = type is String && ExceptionType.all.contains(type)
        ? TaskValidator.parseOverrides(type, body['overrides'], errors)
        : null;

    if (errors.isNotEmpty) throw ApiException.validation(errors);

    if (!_engine.occursOn(t, date!)) {
      throw const ApiException.validation({
        'occurrenceDate': 'Görev bu gün tekrarlamıyor',
      }, 'Bu gün tekrar kuralına uymuyor.');
    }

    if (overrides != null) {
      final baseStart = _engine.baseStartOn(t, date);
      final start = overrides.startAt ?? baseStart;
      final end = overrides.endAt ?? baseStart.add(t.duration);
      if (!end.isAfter(start)) {
        throw const ApiException.validation({'endAt': 'Bitiş, başlangıçtan sonra olmalı'});
      }
    }

    return _repository.upsertException(
      taskId: t.id,
      occurrenceDate: date,
      type: type as String,
      overrides: overrides,
    );
  }

  Future<void> removeException(String taskId, String occurrenceDate) async {
    final t = await task(taskId);
    final date = LocalDate.tryParse(occurrenceDate);
    final deleted = date != null && await _repository.deleteException(t.id, date);
    if (!deleted) throw const ApiException.notFound('İstisna bulunamadı.');
  }

  Future<TaskValidator> _validator() async {
    final calendars = await _repository.listCalendars();
    return TaskValidator(calendarIds: {for (final c in calendars) c.id});
  }

  static bool _isUuid(String id) => _uuidPattern.hasMatch(id);
}
