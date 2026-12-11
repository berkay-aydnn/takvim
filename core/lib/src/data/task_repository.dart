import '../domain/local_date.dart';
import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../models/task.dart';

abstract interface class TaskRepository {
  Future<List<CalendarLayer>> listCalendars();

  Future<List<TaskTemplate>> listTemplates();

  Future<TaskTemplate?> insertTemplate(TaskTemplateDraft draft);

  Future<TaskTemplate?> updateTemplate(
    String id,
    TaskTemplateDraft Function(TaskTemplate) applyPatch,
  );

  Future<bool> reorderTemplates(List<String> ids);

  Future<bool> deleteTemplate(String id);

  Future<List<Task>> listTasks();

  Future<List<Task>> listTasksStartingBefore(DateTime to);

  Future<Task?> findTask(String id);

  Future<Task> insertTask(TaskDraft draft);

  Future<Task?> updateTask(String id, TaskDraft draft);

  Future<bool> deleteTask(String id);

  Future<List<RecurrenceException>> listExceptions(Iterable<String> taskIds);

  Future<RecurrenceException> upsertException({
    required String taskId,
    required LocalDate occurrenceDate,
    required String type,
    required OccurrenceOverrides? overrides,
  });

  Future<bool> deleteException(String taskId, LocalDate occurrenceDate);

  Future<void> deleteExceptionsOf(String taskId);
}
