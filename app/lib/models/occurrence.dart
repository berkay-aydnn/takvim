import 'task.dart';

class Occurrence {
  const Occurrence({
    required this.taskId,
    required this.occurrenceDate,
    required this.startAt,
    required this.endAt,
    required this.title,
    required this.status,
    required this.priority,
    required this.description,
    required this.calendarId,
    required this.color,
    required this.location,
    required this.instructor,
    required this.reminderMinutesBefore,
    required this.isRecurring,
    required this.isModified,
  });

  factory Occurrence.fromJson(Map<String, dynamic> json) => Occurrence(
    taskId: json['taskId'] as String,
    occurrenceDate: json['occurrenceDate'] as String,
    startAt: DateTime.parse(json['startAt'] as String).toLocal(),
    endAt: DateTime.parse(json['endAt'] as String).toLocal(),
    title: json['title'] as String,
    status: TaskStatus.parse(json['status'] as String),
    priority: json['priority'] as String,
    description: json['description'] as String?,
    calendarId: json['calendarId'] as String,
    color: json['color'] as String?,
    location: json['location'] as String?,
    instructor: json['instructor'] as String?,
    reminderMinutesBefore: json['reminderMinutesBefore'] as int?,
    isRecurring: json['isRecurring'] as bool,
    isModified: json['isModified'] as bool,
  );

  final String taskId;
  final String occurrenceDate;
  final DateTime startAt;
  final DateTime endAt;
  final String title;
  final TaskStatus status;
  final String priority;
  final String? description;
  final String calendarId;
  final String? color;
  final String? location;
  final String? instructor;
  final int? reminderMinutesBefore;
  final bool isRecurring;
  final bool isModified;

  String get key => '$taskId|$occurrenceDate';
  bool get isDone => status == TaskStatus.done;
  Duration get duration => endAt.difference(startAt);

  bool touches(DateTime from, DateTime to) => startAt.isBefore(to) && endAt.isAfter(from);
}
