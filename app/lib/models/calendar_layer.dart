class CalendarLayer {
  const CalendarLayer({
    required this.id,
    required this.name,
    required this.kind,
    required this.color,
  });

  factory CalendarLayer.fromJson(Map<String, dynamic> json) => CalendarLayer(
    id: json['id'] as String,
    name: json['name'] as String,
    kind: json['kind'] as String,
    color: json['color'] as String,
  );

  final String id;
  final String name;
  final String kind;
  final String color;

  bool get isCourse => kind == 'course';
  bool get isPersonal => kind == 'personal';
}

class TaskTemplate {
  const TaskTemplate({
    required this.id,
    required this.title,
    required this.durationMinutes,
    required this.calendarId,
    required this.color,
    required this.reminderMinutesBefore,
    this.defaultStartTime,
  });

  static const limit = 10;

  factory TaskTemplate.fromJson(Map<String, dynamic> json) => TaskTemplate(
    id: json['id'] as String,
    title: json['title'] as String,
    durationMinutes: json['durationMinutes'] as int,
    calendarId: json['calendarId'] as String,
    color: json['color'] as String?,
    reminderMinutesBefore: json['reminderMinutesBefore'] as int?,
    defaultStartTime: json['defaultStartTime'] as String?,
  );

  final String id;
  final String title;
  final int durationMinutes;
  final String calendarId;
  final String? color;
  final int? reminderMinutesBefore;
  final String? defaultStartTime;
}

class TaskTemplateInput {
  const TaskTemplateInput({
    required this.title,
    required this.durationMinutes,
    required this.calendarId,
    this.color,
    this.reminderMinutesBefore,
    this.defaultStartTime,
  });

  final String title;
  final int durationMinutes;
  final String calendarId;
  final String? color;
  final int? reminderMinutesBefore;
  final String? defaultStartTime;

  Map<String, Object?> toJson() => {
    'title': title.trim(),
    'durationMinutes': durationMinutes,
    'calendarId': calendarId,
    'color': color,
    'reminderMinutesBefore': reminderMinutesBefore,
    'defaultStartTime': defaultStartTime,
  };
}
