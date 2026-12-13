class CalendarLayer {
  const CalendarLayer({
    required this.id,
    required this.name,
    required this.kind,
    required this.color,
  });

  final String id;
  final String name;
  final String kind;
  final String color;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'kind': kind, 'color': color};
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
    'title': title,
    'durationMinutes': durationMinutes,
    'color': color,
    'description': description,
    'location': location,
    'instructor': instructor,
    'reminderMinutesBefore': reminderMinutesBefore,
    'defaultStartTime': defaultStartTime,
  };
}

class TaskTemplateDraft {
  const TaskTemplateDraft({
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
    'title': title,
    'durationMinutes': durationMinutes,
    'calendarId': calendarId,
    'color': color,
    'description': description,
    'location': location,
    'instructor': instructor,
    'reminderMinutesBefore': reminderMinutesBefore,
    'defaultStartTime': defaultStartTime,
    'subTemplates': [for (final s in subTemplates) s.toJson()],
  };
}

class TaskTemplate extends TaskTemplateDraft {
  const TaskTemplate({
    required this.id,
    required super.title,
    required super.durationMinutes,
    required super.calendarId,
    required super.color,
    required super.reminderMinutesBefore,
    super.defaultStartTime,
    super.description,
    super.location,
    super.instructor,
    super.subTemplates = const [],
  });

  TaskTemplate.fromDraft(this.id, TaskTemplateDraft draft)
    : super(
        title: draft.title,
        durationMinutes: draft.durationMinutes,
        calendarId: draft.calendarId,
        color: draft.color,
        reminderMinutesBefore: draft.reminderMinutesBefore,
        defaultStartTime: draft.defaultStartTime,
        description: draft.description,
        location: draft.location,
        instructor: draft.instructor,
        subTemplates: draft.subTemplates,
      );

  final String id;

  @override
  Map<String, Object?> toJson() => {'id': id, ...super.toJson()};
}
