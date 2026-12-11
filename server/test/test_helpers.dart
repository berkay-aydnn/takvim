import 'package:takvim_server/takvim_server.dart';

Task makeTask({
  String id = 'task-1',
  String title = 'Ders',
  required String startAt,
  required String endAt,
  String timezone = 'Europe/Istanbul',
  Recurrence? recurrence,
}) {
  final created = DateTime.utc(2026, 1, 1);
  return Task(
    id: id,
    title: title,
    description: null,
    startAt: parseInstant(startAt)!,
    endAt: parseInstant(endAt)!,
    timezone: timezone,
    status: TaskStatus.todo,
    priority: TaskPriority.medium,
    calendarId: 'cal-ders',
    color: null,
    location: null,
    instructor: null,
    reminderMinutesBefore: null,
    recurrence: recurrence,
    createdAt: created,
    updatedAt: created,
  );
}

Recurrence rule(String frequency, {int interval = 1, List<String>? byWeekday, String? until}) =>
    Recurrence(
      frequency: frequency,
      interval: interval,
      byWeekday: byWeekday,
      until: until == null ? null : LocalDate.tryParse(until),
    );
