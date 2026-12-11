part of 'memory_task_repository.dart';

Map<String, Object?> buildSnapshot({
  required Iterable<CalendarLayer> calendars,
  required Iterable<TaskTemplate> templates,
  required Iterable<Task> tasks,
  required Iterable<RecurrenceException> exceptions,
  DateTime? exportedAt,
}) => {
  'format': 'takvim-snapshot',
  'version': 1,
  'exportedAt': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
  'calendars': calendars.map((item) => item.toJson()).toList(),
  'templates': templates.map((item) => item.toJson()).toList(),
  'tasks': [
    for (final task in tasks)
      {
        ...task.toJson(),
        'startAt': task.startAt.toUtc().toIso8601String(),
        'endAt': task.endAt.toUtc().toIso8601String(),
        'createdAt': task.createdAt.toUtc().toIso8601String(),
        'updatedAt': task.updatedAt.toUtc().toIso8601String(),
      },
  ],
  'exceptions': [
    for (final exception in exceptions)
      {
        ...exception.toJson(),
        if (exception.overrides case final overrides?)
          'overrides': {
            ...overrides.toJson(),
            if (overrides.startAt case final start?) 'startAt': start.toUtc().toIso8601String(),
            if (overrides.endAt case final end?) 'endAt': end.toUtc().toIso8601String(),
          },
      },
  ],
};

Map<String, Object?> exportSnapshot(MemoryTaskRepository repository, {DateTime? exportedAt}) =>
    buildSnapshot(
      calendars: repository._calendars,
      templates: repository._orderedTemplates(),
      tasks: repository._tasks.values,
      exceptions: repository._exceptions,
      exportedAt: exportedAt ?? repository._clock(),
    );

const maxSnapshotBytes = 32 * 1024 * 1024;

void importSnapshot(MemoryTaskRepository repository, Object? json) {
  try {
    if (json is String && json.length > maxSnapshotBytes) {
      throw const SnapshotFormatException('Takvim dosyası çok büyük.');
    }
    final snapshot = _snapshotObject(json is String ? jsonDecode(json) : json);
    if (snapshot['format'] != 'takvim-snapshot') {
      throw const SnapshotFormatException('Dosya biçimi takvim-snapshot olmalı.');
    }
    if (snapshot['version'] is! int || snapshot['version'] != 1) {
      throw const SnapshotFormatException('Takvim dosyasının sürümü desteklenmiyor.');
    }
    _snapshotInstant(snapshot['exportedAt'], 'exportedAt');

    final calendars = <String, CalendarLayer>{};
    for (final row in _snapshotRows(snapshot, 'calendars')) {
      final id = _snapshotText(row, 'id');
      final kind = _snapshotText(row, 'kind');
      final color = _snapshotText(row, 'color');
      if (!{'course', 'personal', 'work'}.contains(kind) ||
          !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)) {
        throw const SnapshotFormatException('Takvim türü veya rengi geçersiz.');
      }
      _addSnapshotItem(
        calendars,
        id,
        CalendarLayer(id: id, name: _snapshotText(row, 'name'), kind: kind, color: color),
      );
    }

    if (calendars.isEmpty) {
      throw const SnapshotFormatException('Takvim dosyasında en az bir takvim olmalı.');
    }

    initializeTakvimTimeZones();
    final validator = TaskValidator(calendarIds: calendars.keys.toSet());
    final templates = <String, TaskTemplate>{};
    for (final row in _snapshotRows(snapshot, 'templates')) {
      final id = _snapshotText(row, 'id');
      _addSnapshotItem(
        templates,
        id,
        TaskTemplate.fromDraft(id, validator.parseTemplateDraft(row)),
      );
    }
    if (templates.length > TaskTemplateDraft.limit) {
      throw const SnapshotFormatException('Takvim dosyasında en fazla 10 şablon olabilir.');
    }

    final tasks = <String, Task>{};
    for (final row in _snapshotRows(snapshot, 'tasks')) {
      final id = _snapshotUuid(row, 'id');
      _snapshotInstant(row['startAt'], 'startAt');
      _snapshotInstant(row['endAt'], 'endAt');
      _addSnapshotItem(
        tasks,
        id,
        Task.fromDraft(
          validator.parseDraft(row),
          id: id,
          createdAt: _snapshotInstant(row['createdAt'], 'createdAt'),
          updatedAt: _snapshotInstant(row['updatedAt'], 'updatedAt'),
        ),
      );
    }

    final exceptions = <String, RecurrenceException>{};
    final occurrences = <(String, LocalDate)>{};
    for (final row in _snapshotRows(snapshot, 'exceptions')) {
      final id = _snapshotUuid(row, 'id');
      final taskId = _snapshotUuid(row, 'taskId');
      final date = LocalDate.tryParse(_snapshotText(row, 'occurrenceDate'));
      final type = _snapshotText(row, 'type');
      final task = tasks[taskId];
      if (task == null ||
          task.recurrence == null ||
          date == null ||
          !ExceptionType.all.contains(type)) {
        throw const SnapshotFormatException('Tekrar istisnasının görev, tarih veya türü geçersiz.');
      }
      if (!occurrences.add((taskId, date))) {
        throw const SnapshotFormatException('Aynı görev ve gün için birden fazla istisna var.');
      }
      final errors = <String, String>{};
      final rawOverrides = row['overrides'];
      final overrides = TaskValidator.parseOverrides(type, rawOverrides, errors);
      if (errors.isNotEmpty || (type == ExceptionType.cancelled && rawOverrides != null)) {
        throw const SnapshotFormatException('Tekrar istisnasının değişiklik alanları geçersiz.');
      }
      if (rawOverrides is Map && overrides != null) {
        if (overrides.startAt != null) _snapshotInstant(rawOverrides['startAt'], 'startAt');
        if (overrides.endAt != null) _snapshotInstant(rawOverrides['endAt'], 'endAt');
        final start = overrides.startAt;
        final end = overrides.endAt;
        if (start != null && end != null && !end.isAfter(start)) {
          throw const SnapshotFormatException(
            'Tekrar istisnasında bitiş başlangıçtan sonra olmalı.',
          );
        }
      }
      _addSnapshotItem(
        exceptions,
        id,
        RecurrenceException(
          id: id,
          taskId: taskId,
          occurrenceDate: date,
          type: type,
          overrides: overrides,
        ),
      );
    }

    repository._calendars = List.unmodifiable(calendars.values);
    repository._templates
      ..clear()
      ..addAll(templates);
    repository._templateSortOrders
      ..clear()
      ..addEntries(templates.keys.indexed.map((entry) => MapEntry(entry.$2, entry.$1)));
    repository._tasks
      ..clear()
      ..addAll(tasks);
    repository._exceptions
      ..clear()
      ..addAll(exceptions.values);
  } on ApiException catch (error) {
    final fields = error.fields?.values.join(', ') ?? error.message;
    throw SnapshotFormatException('Takvim dosyasında geçersiz veri var. $fields');
  } on SnapshotFormatException {
    rethrow;
  } on FormatException {
    throw const SnapshotFormatException('Takvim dosyası geçerli JSON içermiyor.');
  }
}

class SnapshotFormatException extends FormatException {
  const SnapshotFormatException(super.message);
}

Map<String, Object?> _snapshotObject(Object? value) {
  if (value is Map<String, Object?>) return value;
  throw const SnapshotFormatException('Takvim dosyasındaki kayıt bir JSON nesnesi olmalı.');
}

Iterable<Map<String, Object?>> _snapshotRows(Map<String, Object?> snapshot, String field) {
  final value = snapshot[field];
  if (value is List) return value.map(_snapshotObject);
  throw SnapshotFormatException('Takvim dosyasındaki $field alanı bir dizi olmalı.');
}

String _snapshotText(Map<String, Object?> record, String field) {
  final value = record[field];
  if (value is String && value.trim().isNotEmpty) return value;
  throw SnapshotFormatException('Takvim dosyasındaki $field alanı boş olmayan bir metin olmalı.');
}

final _snapshotUuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

String _snapshotUuid(Map<String, Object?> record, String field) {
  final value = _snapshotText(record, field);
  if (_snapshotUuidPattern.hasMatch(value)) return value;
  throw SnapshotFormatException('Takvim dosyasındaki $field kimliği geçersiz.');
}

DateTime _snapshotInstant(Object? value, String field) {
  final instant = parseInstant(value);
  if (instant != null && value is String && LocalDate.tryParse(value.substring(0, 10)) != null) {
    final hour = int.parse(value.substring(11, 13));
    final minute = int.parse(value.substring(14, 16));
    final second = value[16] == ':' ? int.parse(value.substring(17, 19)) : 0;
    if (hour < 24 && minute < 60 && second < 60) return instant;
  }
  throw SnapshotFormatException('Takvim dosyasındaki $field zamanı geçersiz.');
}

void _addSnapshotItem<T>(Map<String, T> items, String id, T item) {
  if (items.containsKey(id)) {
    throw SnapshotFormatException('Takvim dosyasında yinelenen kimlik var ($id).');
  }
  items[id] = item;
}

Map<String, Object?> _memorySnapshot(MemoryTaskRepository repository, DateTime? exportedAt) =>
    exportSnapshot(repository, exportedAt: exportedAt);

void _importMemorySnapshot(MemoryTaskRepository repository, Object? json) =>
    importSnapshot(repository, json);
