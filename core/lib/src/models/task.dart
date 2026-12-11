import '../domain/local_date.dart';
import '../domain/time_format.dart';

abstract final class Frequency {
  static const daily = 'daily';
  static const weekly = 'weekly';
  static const monthly = 'monthly';
  static const all = {daily, weekly, monthly};
}

abstract final class TaskStatus {
  static const todo = 'todo';
  static const inProgress = 'in_progress';
  static const done = 'done';
  static const cancelled = 'cancelled';
  static const all = {todo, inProgress, done, cancelled};
}

abstract final class TaskPriority {
  static const low = 'low';
  static const medium = 'medium';
  static const high = 'high';
  static const all = {low, medium, high};
}

class Recurrence {
  const Recurrence({
    required this.frequency,
    required this.interval,
    required this.byWeekday,
    required this.until,
  });

  final String frequency;
  final int interval;
  final List<String>? byWeekday;
  final LocalDate? until;

  Map<String, Object?> toJson() => {
    'frequency': frequency,
    'interval': interval,
    'byWeekday': byWeekday,
    'until': until?.toString(),
  };
}

class TaskDraft {
  const TaskDraft({
    required this.title,
    required this.description,
    required this.startAt,
    required this.endAt,
    required this.timezone,
    required this.status,
    required this.priority,
    required this.calendarId,
    required this.color,
    required this.location,
    required this.instructor,
    required this.reminderMinutesBefore,
    required this.recurrence,
  });

  final String title;
  final String? description;
  final DateTime startAt;
  final DateTime endAt;
  final String timezone;
  final String status;
  final String priority;
  final String calendarId;
  final String? color;
  final String? location;
  final String? instructor;
  final int? reminderMinutesBefore;
  final Recurrence? recurrence;

  Map<String, Object?> toJson() => {
    'title': title,
    'description': description,
    'startAt': formatInstant(startAt),
    'endAt': formatInstant(endAt),
    'timezone': timezone,
    'status': status,
    'priority': priority,
    'calendarId': calendarId,
    'color': color,
    'location': location,
    'instructor': instructor,
    'reminderMinutesBefore': reminderMinutesBefore,
    'recurrence': recurrence?.toJson(),
  };
}

class Task extends TaskDraft {
  const Task({
    required this.id,
    required super.title,
    required super.description,
    required super.startAt,
    required super.endAt,
    required super.timezone,
    required super.status,
    required super.priority,
    required super.calendarId,
    required super.color,
    required super.location,
    required super.instructor,
    required super.reminderMinutesBefore,
    required super.recurrence,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Task.fromDraft(
    TaskDraft draft, {
    required String id,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) => Task(
    id: id,
    title: draft.title,
    description: draft.description,
    startAt: draft.startAt,
    endAt: draft.endAt,
    timezone: draft.timezone,
    status: draft.status,
    priority: draft.priority,
    calendarId: draft.calendarId,
    color: draft.color,
    location: draft.location,
    instructor: draft.instructor,
    reminderMinutesBefore: draft.reminderMinutesBefore,
    recurrence: draft.recurrence,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  final String id;
  final DateTime createdAt;
  final DateTime updatedAt;

  Duration get duration => endAt.difference(startAt);

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    ...super.toJson(),
    'createdAt': formatInstant(createdAt),
    'updatedAt': formatInstant(updatedAt),
  };
}
