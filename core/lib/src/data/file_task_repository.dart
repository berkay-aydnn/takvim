part of 'memory_task_repository.dart';

class FileTaskRepository implements TaskRepository {
  FileTaskRepository._(this._file, this._memory, this._hasValidPrimary);

  final File _file;
  MemoryTaskRepository _memory;
  bool _hasValidPrimary;
  Future<void> _pending = Future<void>.value();

  static Future<FileTaskRepository> open(File file, {DateTime Function()? clock}) async {
    final primary = file.absolute;
    final backup = File('${primary.path}.bak');
    final memory = MemoryTaskRepository(clock: clock);
    initializeTakvimTimeZones();
    if (await primary.exists()) {
      try {
        await _load(memory, primary);
        return FileTaskRepository._(primary, memory, true);
      } on SnapshotFormatException {
        if (!await backup.exists()) rethrow;
      } on FileSystemException {
        if (!await backup.exists()) rethrow;
      }
    }

    if (await backup.exists()) {
      try {
        await _load(memory, backup);
      } on SnapshotFormatException catch (error) {
        throw SnapshotFormatException('Takvim yedeği açılamadı. ${error.message}');
      }
    }
    return FileTaskRepository._(primary, memory, false);
  }

  static Future<void> _load(MemoryTaskRepository memory, File file) async {
    if (await file.length() > maxSnapshotBytes) {
      throw const SnapshotFormatException('Takvim dosyası çok büyük.');
    }
    final bytes = await file.readAsBytes();
    try {
      _importMemorySnapshot(memory, utf8.decode(bytes));
    } on SnapshotFormatException {
      rethrow;
    } on FormatException {
      throw const SnapshotFormatException('Takvim dosyası UTF-8 biçiminde olmalı.');
    }
  }

  Map<String, Object?> exportSnapshot({DateTime? exportedAt}) =>
      _memorySnapshot(_memory, exportedAt);

  Future<void> importSnapshot(Object? json) => _write((draft) async {
    _importMemorySnapshot(draft, json);
  });

  Future<T> _write<T>(
    Future<T> Function(MemoryTaskRepository) mutate, {
    bool Function(T)? changed,
  }) {
    final write = _pending.then((_) async {
      final draft = MemoryTaskRepository(clock: _memory._clock)
        .._calendars = _memory._calendars
        .._tasks.addAll(_memory._tasks)
        .._exceptions.addAll(_memory._exceptions);
      draft._templates
        ..clear()
        ..addAll(_memory._templates);
      draft._templateSortOrders
        ..clear()
        ..addAll(_memory._templateSortOrders);

      final result = await mutate(draft);
      if (changed != null && !changed(result)) return result;
      await _save(draft);
      _memory = draft;
      return result;
    });
    _pending = write.then((_) {}, onError: (Object _, StackTrace _) {});
    return write;
  }

  Future<void> _save(MemoryTaskRepository draft) async {
    final parent = await _file.parent.create(recursive: true);
    final temporary = await parent.createTemp('.takvim-');
    try {
      final next = File('${temporary.path}/snapshot');
      await next.writeAsString(jsonEncode(_memorySnapshot(draft, null)), flush: true);
      if (_hasValidPrimary) {
        final backup = await _file.copy('${temporary.path}/backup');
        await backup.rename('${_file.path}.bak');
      }
      await next.rename(_file.path);
      _hasValidPrimary = true;
    } finally {
      await _cleanTemporary(temporary);
    }
  }

  Future<void> _cleanTemporary(Directory temporary) async {
    try {
      await temporary.delete(recursive: true);
    } on FileSystemException {
      return;
    }
  }

  @override
  Future<List<CalendarLayer>> listCalendars() => _memory.listCalendars();

  @override
  Future<List<TaskTemplate>> listTemplates() => _memory.listTemplates();

  @override
  Future<TaskTemplate?> insertTemplate(TaskTemplateDraft draft) =>
      _write((repo) => repo.insertTemplate(draft), changed: (result) => result != null);

  @override
  Future<TaskTemplate?> updateTemplate(
    String id,
    TaskTemplateDraft Function(TaskTemplate) applyPatch,
  ) => _write((repo) => repo.updateTemplate(id, applyPatch), changed: (result) => result != null);

  @override
  Future<bool> deleteTemplate(String id) =>
      _write((repo) => repo.deleteTemplate(id), changed: (result) => result);

  @override
  Future<bool> reorderTemplates(List<String> ids) {
    final order = List<String>.of(ids);
    return _write((repo) => repo.reorderTemplates(order), changed: (result) => result);
  }

  @override
  Future<List<Task>> listTasks() => _memory.listTasks();

  @override
  Future<List<Task>> listTasksStartingBefore(DateTime to) => _memory.listTasksStartingBefore(to);

  @override
  Future<Task?> findTask(String id) => _memory.findTask(id);

  @override
  Future<Task> insertTask(TaskDraft draft) => _write((repo) => repo.insertTask(draft));

  @override
  Future<Task?> updateTask(String id, TaskDraft draft) =>
      _write((repo) => repo.updateTask(id, draft), changed: (result) => result != null);

  @override
  Future<bool> deleteTask(String id) =>
      _write((repo) => repo.deleteTask(id), changed: (result) => result);

  @override
  Future<List<RecurrenceException>> listExceptions(Iterable<String> taskIds) =>
      _memory.listExceptions(taskIds);

  @override
  Future<RecurrenceException> upsertException({
    required String taskId,
    required LocalDate occurrenceDate,
    required String type,
    required OccurrenceOverrides? overrides,
  }) => _write(
    (repo) => repo.upsertException(
      taskId: taskId,
      occurrenceDate: occurrenceDate,
      type: type,
      overrides: overrides,
    ),
  );

  @override
  Future<bool> deleteException(String taskId, LocalDate occurrenceDate) =>
      _write((repo) => repo.deleteException(taskId, occurrenceDate), changed: (result) => result);

  @override
  Future<void> deleteExceptionsOf(String taskId) =>
      _write((repo) => repo.deleteExceptionsOf(taskId));
}
