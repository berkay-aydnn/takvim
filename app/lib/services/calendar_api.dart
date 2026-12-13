import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../models/task.dart';

abstract interface class CalendarApi {
  Future<List<CalendarLayer>> fetchCalendars();
  Future<List<TaskTemplate>> fetchTemplates();
  Future<TaskTemplate> createTemplate(TaskTemplateInput input);
  Future<TaskTemplate> updateTemplate(String id, Map<String, Object?> patch);
  Future<void> deleteTemplate(String id);
  Future<void> reorderTemplates(List<String> ids);
  Future<List<Occurrence>> fetchOccurrences(DateTime from, DateTime to);
  Future<Task> fetchTask(String id);
  Future<Task> createTask(TaskInput input);
  Future<Task> updateTask(String id, Map<String, Object?> patch);
  Future<void> deleteTask(String id);
  Future<void> cancelOccurrence(String taskId, String occurrenceDate);
  Future<void> modifyOccurrence(
    String taskId,
    String occurrenceDate,
    Map<String, Object?> overrides,
  );
}
