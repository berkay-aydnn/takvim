import '../domain/local_date.dart';
import '../domain/time_format.dart';
import 'task.dart';

abstract final class ExceptionType {
  static const cancelled = 'cancelled';
  static const modified = 'modified';
  static const all = {cancelled, modified};
}

class OccurrenceOverrides {
  const OccurrenceOverrides({this.title, this.startAt, this.endAt, this.status});

  static const allowedKeys = {'title', 'startAt', 'endAt', 'status'};

  final String? title;
  final DateTime? startAt;
  final DateTime? endAt;
  final String? status;

  Map<String, Object?> toJson() => {
    if (title != null) 'title': title,
    if (startAt != null) 'startAt': formatInstant(startAt!),
    if (endAt != null) 'endAt': formatInstant(endAt!),
    if (status != null) 'status': status,
  };
}

class RecurrenceException {
  const RecurrenceException({
    required this.id,
    required this.taskId,
    required this.occurrenceDate,
    required this.type,
    required this.overrides,
  });

  final String id;
  final String taskId;
  final LocalDate occurrenceDate;
  final String type;
  final OccurrenceOverrides? overrides;

  Map<String, Object?> toJson() => {
    'id': id,
    'taskId': taskId,
    'occurrenceDate': occurrenceDate.toString(),
    'type': type,
    'overrides': overrides?.toJson(),
  };
}

class Occurrence {
  const Occurrence({
    required this.task,
    required this.occurrenceDate,
    required this.startAt,
    required this.endAt,
    required this.title,
    required this.status,
    required this.isModified,
  });

  final Task task;
  final LocalDate occurrenceDate;
  final DateTime startAt;
  final DateTime endAt;
  final String title;
  final String status;
  final bool isModified;

  Map<String, Object?> toJson() => {
    'taskId': task.id,
    'occurrenceDate': occurrenceDate.toString(),
    'startAt': formatInstant(startAt),
    'endAt': formatInstant(endAt),
    'title': title,
    'status': status,
    'priority': task.priority,
    'description': task.description,
    'calendarId': task.calendarId,
    'color': task.color,
    'location': task.location,
    'instructor': task.instructor,
    'reminderMinutesBefore': task.reminderMinutesBefore,
    'isRecurring': task.recurrence != null,
    'isModified': isModified,
  };
}
