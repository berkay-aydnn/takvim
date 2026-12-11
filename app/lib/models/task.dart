enum Frequency {
  daily('daily'),
  weekly('weekly'),
  monthly('monthly');

  const Frequency(this.value);

  final String value;

  static Frequency parse(String value) => values.firstWhere((f) => f.value == value);
}

enum TaskStatus {
  todo('todo'),
  inProgress('in_progress'),
  done('done'),
  cancelled('cancelled');

  const TaskStatus(this.value);

  final String value;

  static TaskStatus parse(String value) => values.firstWhere((s) => s.value == value);
}

const weekdayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

class Recurrence {
  const Recurrence({required this.frequency, this.interval = 1, this.byWeekday, this.until});

  factory Recurrence.fromJson(Map<String, dynamic> json) => Recurrence(
    frequency: Frequency.parse(json['frequency'] as String),
    interval: json['interval'] as int? ?? 1,
    byWeekday: (json['byWeekday'] as List?)?.cast<String>(),
    until: json['until'] as String?,
  );

  final Frequency frequency;
  final int interval;
  final List<String>? byWeekday;
  final String? until;

  Map<String, Object?> toJson() => {
    'frequency': frequency.value,
    'interval': interval,
    'byWeekday': byWeekday,
    'until': until,
  };
}

class TaskInput {
  const TaskInput({
    required this.title,
    required this.description,
    required this.startAt,
    required this.endAt,
    required this.timezone,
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
  final String calendarId;
  final String? color;
  final String? location;
  final String? instructor;
  final int? reminderMinutesBefore;
  final Recurrence? recurrence;

  Map<String, Object?> toJson() => {
    'title': title,
    'description': description,
    'startAt': startAt.toUtc().toIso8601String(),
    'endAt': endAt.toUtc().toIso8601String(),
    'timezone': timezone,
    'calendarId': calendarId,
    'color': color,
    'location': location,
    'instructor': instructor,
    'reminderMinutesBefore': reminderMinutesBefore,
    'recurrence': recurrence?.toJson(),
  };
}

class Task {
  const Task({
    required this.id,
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

  factory Task.fromJson(Map<String, dynamic> json) => Task(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String?,
    startAt: DateTime.parse(json['startAt'] as String),
    endAt: DateTime.parse(json['endAt'] as String),
    timezone: json['timezone'] as String,
    status: TaskStatus.parse(json['status'] as String),
    priority: json['priority'] as String,
    calendarId: json['calendarId'] as String,
    color: json['color'] as String?,
    location: json['location'] as String?,
    instructor: json['instructor'] as String?,
    reminderMinutesBefore: json['reminderMinutesBefore'] as int?,
    recurrence: json['recurrence'] == null
        ? null
        : Recurrence.fromJson(json['recurrence'] as Map<String, dynamic>),
  );

  final String id;
  final String title;
  final String? description;
  final DateTime startAt;
  final DateTime endAt;
  final String timezone;
  final TaskStatus status;
  final String priority;
  final String calendarId;
  final String? color;
  final String? location;
  final String? instructor;
  final int? reminderMinutesBefore;
  final Recurrence? recurrence;
}
