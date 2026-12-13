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

class TaskSubTemplate {
  const TaskSubTemplate({
    required this.id,
    required this.title,
    required this.durationMinutes,
    this.color,
    this.description,
    this.location,
    this.instructor,
    this.reminderMinutesBefore,
    this.defaultStartTime,
  });

  static const limit = 20;

  factory TaskSubTemplate.fromJson(Map<String, dynamic> json) => TaskSubTemplate(
    id: json['id'] as String,
    title: json['title'] as String,
    durationMinutes: json['durationMinutes'] as int,
    color: json['color'] as String?,
    description: json['description'] as String?,
    location: json['location'] as String?,
    instructor: json['instructor'] as String?,
    reminderMinutesBefore: json['reminderMinutesBefore'] as int?,
    defaultStartTime: json['defaultStartTime'] as String?,
  );

  final String id;
  final String title;
  final int durationMinutes;
  final String? color;
  final String? description;
  final String? location;
  final String? instructor;
  final int? reminderMinutesBefore;
  final String? defaultStartTime;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title.trim(),
    'durationMinutes': durationMinutes,
    'color': color,
    'description': _trimOrNull(description),
    'location': _trimOrNull(location),
    'instructor': _trimOrNull(instructor),
    'reminderMinutesBefore': reminderMinutesBefore,
    'defaultStartTime': defaultStartTime,
  };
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
    this.description,
    this.location,
    this.instructor,
    this.subTemplates = const [],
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
    description: json['description'] as String?,
    location: json['location'] as String?,
    instructor: json['instructor'] as String?,
    subTemplates: [
      for (final item in (json['subTemplates'] as List? ?? const []))
        TaskSubTemplate.fromJson((item as Map).cast<String, dynamic>()),
    ],
  );

  final String id;
  final String title;
  final int durationMinutes;
  final String calendarId;
  final String? color;
  final int? reminderMinutesBefore;
  final String? defaultStartTime;
  final String? description;
  final String? location;
  final String? instructor;
  final List<TaskSubTemplate> subTemplates;

  TaskTemplate resolveSubTemplate(TaskSubTemplate sub) => TaskTemplate(
    id: '$id::${sub.id}',
    title: sub.title,
    durationMinutes: sub.durationMinutes,
    calendarId: calendarId,
    color: sub.color ?? color,
    reminderMinutesBefore: sub.reminderMinutesBefore,
    defaultStartTime: sub.defaultStartTime ?? defaultStartTime,
    description: sub.description ?? description,
    location: sub.location ?? location,
    instructor: sub.instructor ?? instructor,
  );

  TaskTemplateInput toInput({String? title, List<TaskSubTemplate>? subTemplates}) =>
      TaskTemplateInput(
        title: title ?? this.title,
        durationMinutes: durationMinutes,
        calendarId: calendarId,
        color: color,
        reminderMinutesBefore: reminderMinutesBefore,
        defaultStartTime: defaultStartTime,
        description: description,
        location: location,
        instructor: instructor,
        subTemplates: subTemplates ?? this.subTemplates,
      );
}

class TaskTemplateInput {
  const TaskTemplateInput({
    required this.title,
    required this.durationMinutes,
    required this.calendarId,
    this.color,
    this.reminderMinutesBefore,
    this.defaultStartTime,
    this.description,
    this.location,
    this.instructor,
    this.subTemplates = const [],
  });

  final String title;
  final int durationMinutes;
  final String calendarId;
  final String? color;
  final int? reminderMinutesBefore;
  final String? defaultStartTime;
  final String? description;
  final String? location;
  final String? instructor;
  final List<TaskSubTemplate> subTemplates;

  Map<String, Object?> toJson() => {
    'title': title.trim(),
    'durationMinutes': durationMinutes,
    'calendarId': calendarId,
    'color': color,
    'description': _trimOrNull(description),
    'location': _trimOrNull(location),
    'instructor': _trimOrNull(instructor),
    'reminderMinutesBefore': reminderMinutesBefore,
    'defaultStartTime': defaultStartTime,
    'subTemplates': [for (final s in subTemplates) s.toJson()],
  };
}

String? _trimOrNull(String? value) {
  final trimmed = value?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}
