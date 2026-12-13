import 'package:postgres/postgres.dart';
import 'package:takvim_core/takvim_core.dart';

import 'schema.dart';

class PostgresTaskRepository implements TaskRepository {
  PostgresTaskRepository(this._db);

  final Pool<void> _db;

  static const _taskSelect = '''
    SELECT t.id, t.title, t.description, t.start_at, t.end_at, t.timezone, t.status,
           t.priority, t.calendar_id, t.color, t.location, t.instructor,
           t.reminder_minutes_before, t.created_at, t.updated_at,
           r.frequency, r.repeat_interval, r.by_weekday, r.until
    FROM tasks t
    LEFT JOIN recurrence_rules r ON r.task_id = t.id
  ''';

  Future<void> migrate() async {
    for (final statement in schemaStatements) {
      await _db.execute(statement);
    }
  }

  @override
  Future<List<CalendarLayer>> listCalendars() => _listCalendars(_db);

  Future<List<CalendarLayer>> _listCalendars(Session session) async {
    final rows = await session.execute(
      'SELECT id, name, kind, color FROM calendars ORDER BY sort_order, id',
    );
    return [
      for (final row in rows)
        CalendarLayer(
          id: row[0] as String,
          name: row[1] as String,
          kind: row[2] as String,
          color: row[3] as String,
        ),
    ];
  }

  static const _templateColumns =
      'id, title, duration_minutes, calendar_id, color, reminder_minutes_before, '
      'default_start_time, description, location, instructor, sub_templates';

  @override
  Future<List<TaskTemplate>> listTemplates() => _listTemplates(_db);

  Future<List<TaskTemplate>> _listTemplates(Session session) async {
    final rows = await session.execute(
      'SELECT $_templateColumns FROM templates ORDER BY sort_order, title, id',
    );
    return rows.map(_templateFromRow).toList();
  }

  @override
  Future<TaskTemplate?> insertTemplate(TaskTemplateDraft draft) {
    return _db.runTx((tx) async {
      await tx.execute('LOCK TABLE templates IN SHARE ROW EXCLUSIVE MODE');
      final rows = await tx.execute(
        Sql.named('''
          INSERT INTO templates
            (id, title, duration_minutes, calendar_id, color, reminder_minutes_before,
             default_start_time, description, location, instructor, sub_templates, sort_order)
          SELECT 'tpl-' || gen_random_uuid()::text, @title:text, @durationMinutes:int4,
                 @calendarId:text, @color:text, @reminderMinutesBefore:int8, @defaultStartTime:text,
                 @description:text, @location:text, @instructor:text, @subTemplates:jsonb,
                 (SELECT COALESCE(max(sort_order), 0) + 1 FROM templates)
          WHERE (SELECT count(*) FROM templates) < @limit:int4
          RETURNING $_templateColumns
        '''),
        parameters: {...draft.toJson(), 'limit': TaskTemplateDraft.limit},
      );
      return rows.isEmpty ? null : _templateFromRow(rows.single);
    }, settings: TransactionSettings(isolationLevel: IsolationLevel.readCommitted));
  }

  @override
  Future<TaskTemplate?> updateTemplate(
    String id,
    TaskTemplateDraft Function(TaskTemplate) applyPatch,
  ) {
    return _db.runTx((tx) async {
      await tx.execute('LOCK TABLE templates IN ROW EXCLUSIVE MODE');
      final existing = await tx.execute(
        Sql.named('SELECT $_templateColumns FROM templates WHERE id = @id:text FOR UPDATE'),
        parameters: {'id': id},
      );
      if (existing.isEmpty) return null;

      final draft = applyPatch(_templateFromRow(existing.single));
      final rows = await tx.execute(
        Sql.named('''
          UPDATE templates SET title = @title:text, duration_minutes = @durationMinutes:int4,
            calendar_id = @calendarId:text, color = @color:text,
            reminder_minutes_before = @reminderMinutesBefore:int8,
            default_start_time = @defaultStartTime:text,
            description = @description:text,
            location = @location:text,
            instructor = @instructor:text,
            sub_templates = @subTemplates:jsonb
          WHERE id = @id:text
          RETURNING $_templateColumns
        '''),
        parameters: {...draft.toJson(), 'id': id},
      );
      return _templateFromRow(rows.single);
    }, settings: TransactionSettings(isolationLevel: IsolationLevel.readCommitted));
  }

  @override
  Future<bool> reorderTemplates(List<String> ids) {
    final order = List<String>.of(ids);
    return _db.runTx((tx) async {
      await tx.execute('LOCK TABLE templates IN SHARE ROW EXCLUSIVE MODE');
      final rows = await tx.execute('SELECT id FROM templates');
      final current = rows.map((row) => row[0] as String).toSet();
      if (order.length != current.length ||
          order.toSet().length != order.length ||
          !order.every(current.contains)) {
        return false;
      }
      await tx.execute(
        Sql.named('''
          UPDATE templates AS t SET sort_order = ordering.position::integer - 1
          FROM unnest(@ids:_text) WITH ORDINALITY AS ordering(id, position)
          WHERE t.id = ordering.id
        '''),
        parameters: {'ids': order},
      );
      return true;
    }, settings: TransactionSettings(isolationLevel: IsolationLevel.readCommitted));
  }

  @override
  Future<bool> deleteTemplate(String id) async {
    final result = await _db.execute(
      Sql.named('DELETE FROM templates WHERE id = @id:text'),
      parameters: {'id': id},
    );
    return result.affectedRows > 0;
  }

  TaskTemplate _templateFromRow(ResultRow row) {
    final rawSubs = row[10];
    final subTemplates = <TaskSubTemplate>[
      if (rawSubs is List)
        for (final item in rawSubs)
          if (item is Map)
            TaskSubTemplate(
              id: item['id'] as String,
              title: item['title'] as String,
              durationMinutes: item['durationMinutes'] as int,
              color: item['color'] as String?,
              description: item['description'] as String?,
              location: item['location'] as String?,
              instructor: item['instructor'] as String?,
              reminderMinutesBefore: item['reminderMinutesBefore'] as int?,
              defaultStartTime: item['defaultStartTime'] as String?,
            ),
    ];
    return TaskTemplate(
      id: row[0] as String,
      title: row[1] as String,
      durationMinutes: row[2] as int,
      calendarId: row[3] as String,
      color: row[4] as String?,
      reminderMinutesBefore: row[5] as int?,
      defaultStartTime: row[6] as String?,
      description: row[7] as String?,
      location: row[8] as String?,
      instructor: row[9] as String?,
      subTemplates: List.unmodifiable(subTemplates),
    );
  }

  @override
  Future<List<Task>> listTasks() => _listTasks(_db);

  Future<List<Task>> _listTasks(Session session) async {
    final rows = await session.execute('$_taskSelect ORDER BY t.start_at, t.title');
    return rows.map(_taskFromRow).toList();
  }

  @override
  Future<List<Task>> listTasksStartingBefore(DateTime to) async {
    final rows = await _db.execute(
      Sql.named('$_taskSelect WHERE t.start_at < @to:timestamptz ORDER BY t.start_at'),
      parameters: {'to': to},
    );
    return rows.map(_taskFromRow).toList();
  }

  @override
  Future<Task?> findTask(String id) => _findTask(_db, id);

  @override
  Future<Task> insertTask(TaskDraft draft) {
    return _db.runTx((tx) async {
      final rows = await tx.execute(
        Sql.named('''
          INSERT INTO tasks (title, description, start_at, end_at, timezone, status, priority,
                             calendar_id, color, location, instructor, reminder_minutes_before)
          VALUES (@title, @description, @startAt:timestamptz, @endAt:timestamptz, @timezone,
                  @status, @priority, @calendarId, @color, @location, @instructor,
                  @reminder:int4)
          RETURNING id
        '''),
        parameters: _taskParameters(draft),
      );
      final id = rows.first[0] as String;
      await _writeRecurrence(tx, id, draft.recurrence);
      return (await _findTask(tx, id))!;
    });
  }

  @override
  Future<Task?> updateTask(String id, TaskDraft draft) {
    return _db.runTx((tx) async {
      final result = await tx.execute(
        Sql.named('''
          UPDATE tasks SET
            title = @title, description = @description,
            start_at = @startAt:timestamptz, end_at = @endAt:timestamptz,
            timezone = @timezone, status = @status, priority = @priority,
            calendar_id = @calendarId, color = @color, location = @location,
            instructor = @instructor, reminder_minutes_before = @reminder:int4,
            updated_at = now()
          WHERE id = @id:uuid
        '''),
        parameters: {..._taskParameters(draft), 'id': id},
      );
      if (result.affectedRows == 0) return null;
      await _writeRecurrence(tx, id, draft.recurrence);
      if (draft.recurrence == null) await _deleteExceptionsOf(tx, id);
      return _findTask(tx, id);
    });
  }

  @override
  Future<bool> deleteTask(String id) async {
    final result = await _db.execute(
      Sql.named('DELETE FROM tasks WHERE id = @id:uuid'),
      parameters: {'id': id},
    );
    return result.affectedRows > 0;
  }

  @override
  Future<List<RecurrenceException>> listExceptions(Iterable<String> taskIds) =>
      _listExceptions(_db, taskIds);

  Future<List<RecurrenceException>> _listExceptions(
    Session session,
    Iterable<String> taskIds,
  ) async {
    final rows = await session.execute(
      Sql.named('''
        SELECT id, task_id, occurrence_date, type, overrides
        FROM recurrence_exceptions
        WHERE task_id = ANY(@ids:_uuid)
        ORDER BY occurrence_date
      '''),
      parameters: {'ids': taskIds.toList()},
    );
    return rows.map(_exceptionFromRow).toList();
  }

  @override
  Future<RecurrenceException> upsertException({
    required String taskId,
    required LocalDate occurrenceDate,
    required String type,
    required OccurrenceOverrides? overrides,
  }) async {
    final rows = await _db.execute(
      Sql.named('''
        INSERT INTO recurrence_exceptions (task_id, occurrence_date, type, overrides)
        VALUES (@taskId:uuid, @date:date, @type, @overrides:jsonb)
        ON CONFLICT (task_id, occurrence_date)
        DO UPDATE SET id = gen_random_uuid(), type = EXCLUDED.type, overrides = EXCLUDED.overrides
        RETURNING id, task_id, occurrence_date, type, overrides
      '''),
      parameters: {
        'taskId': taskId,
        'date': occurrenceDate.toUtcMidnight(),
        'type': type,
        'overrides': overrides?.toJson(),
      },
    );
    return _exceptionFromRow(rows.first);
  }

  @override
  Future<bool> deleteException(String taskId, LocalDate occurrenceDate) async {
    final result = await _db.execute(
      Sql.named(
        'DELETE FROM recurrence_exceptions WHERE task_id = @taskId:uuid AND occurrence_date = @date:date',
      ),
      parameters: {'taskId': taskId, 'date': occurrenceDate.toUtcMidnight()},
    );
    return result.affectedRows > 0;
  }

  @override
  Future<void> deleteExceptionsOf(String taskId) => _deleteExceptionsOf(_db, taskId);

  Future<void> _deleteExceptionsOf(Session session, String taskId) async {
    await session.execute(
      Sql.named('DELETE FROM recurrence_exceptions WHERE task_id = @taskId:uuid'),
      parameters: {'taskId': taskId},
    );
  }

  Future<Map<String, Object?>> exportSnapshot() => _db.runTx(
    (tx) async {
      final calendars = await _listCalendars(tx);
      final templates = await _listTemplates(tx);
      final tasks = await _listTasks(tx);
      final exceptions = tasks.isEmpty
          ? const <RecurrenceException>[]
          : await _listExceptions(tx, tasks.map((task) => task.id));
      return buildSnapshot(
        calendars: calendars,
        templates: templates,
        tasks: tasks,
        exceptions: exceptions,
      );
    },
    settings: TransactionSettings(
      isolationLevel: IsolationLevel.repeatableRead,
      accessMode: AccessMode.readOnly,
    ),
  );

  Future<void> deleteAllTasks() async {
    await _db.execute('DELETE FROM tasks');
  }

  Future<Task?> _findTask(Session session, String id) async {
    final rows = await session.execute(
      Sql.named('$_taskSelect WHERE t.id = @id:uuid'),
      parameters: {'id': id},
    );
    return rows.isEmpty ? null : _taskFromRow(rows.first);
  }

  Future<void> _writeRecurrence(Session tx, String taskId, Recurrence? rule) async {
    await tx.execute(
      Sql.named('DELETE FROM recurrence_rules WHERE task_id = @id:uuid'),
      parameters: {'id': taskId},
    );
    if (rule == null) return;
    await tx.execute(
      Sql.named('''
        INSERT INTO recurrence_rules (task_id, frequency, repeat_interval, by_weekday, until)
        VALUES (@id:uuid, @frequency, @interval:int4, @byWeekday:_text, @until:date)
      '''),
      parameters: {
        'id': taskId,
        'frequency': rule.frequency,
        'interval': rule.interval,
        'byWeekday': rule.byWeekday,
        'until': rule.until?.toUtcMidnight(),
      },
    );
  }

  Map<String, Object?> _taskParameters(TaskDraft draft) => {
    'title': draft.title,
    'description': draft.description,
    'startAt': draft.startAt,
    'endAt': draft.endAt,
    'timezone': draft.timezone,
    'status': draft.status,
    'priority': draft.priority,
    'calendarId': draft.calendarId,
    'color': draft.color,
    'location': draft.location,
    'instructor': draft.instructor,
    'reminder': draft.reminderMinutesBefore,
  };

  Task _taskFromRow(ResultRow row) {
    final m = row.toColumnMap();
    final frequency = m['frequency'] as String?;
    return Task(
      id: m['id'] as String,
      title: m['title'] as String,
      description: m['description'] as String?,
      startAt: (m['start_at'] as DateTime).toUtc(),
      endAt: (m['end_at'] as DateTime).toUtc(),
      timezone: m['timezone'] as String,
      status: m['status'] as String,
      priority: m['priority'] as String,
      calendarId: m['calendar_id'] as String,
      color: m['color'] as String?,
      location: m['location'] as String?,
      instructor: m['instructor'] as String?,
      reminderMinutesBefore: m['reminder_minutes_before'] as int?,
      recurrence: frequency == null
          ? null
          : Recurrence(
              frequency: frequency,
              interval: m['repeat_interval'] as int,
              byWeekday: (m['by_weekday'] as List?)?.cast<String>(),
              until: m['until'] == null ? null : LocalDate.fromDateTime(m['until'] as DateTime),
            ),
      createdAt: (m['created_at'] as DateTime).toUtc(),
      updatedAt: (m['updated_at'] as DateTime).toUtc(),
    );
  }

  RecurrenceException _exceptionFromRow(ResultRow row) {
    final m = row.toColumnMap();
    final raw = m['overrides'] as Map<String, dynamic>?;
    return RecurrenceException(
      id: m['id'] as String,
      taskId: m['task_id'] as String,
      occurrenceDate: LocalDate.fromDateTime(m['occurrence_date'] as DateTime),
      type: m['type'] as String,
      overrides: raw == null
          ? null
          : OccurrenceOverrides(
              title: raw['title'] as String?,
              startAt: parseInstant(raw['startAt']),
              endAt: parseInstant(raw['endAt']),
              status: raw['status'] as String?,
            ),
    );
  }
}
