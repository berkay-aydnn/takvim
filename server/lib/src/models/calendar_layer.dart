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

class TaskTemplateDraft {
  const TaskTemplateDraft({
    required this.title,
    required this.durationMinutes,
    required this.calendarId,
    required this.color,
    required this.reminderMinutesBefore,
    this.defaultStartTime,
  });

  static const limit = 10;

  final String title;
  final int durationMinutes;
  final String calendarId;
  final String? color;
  final int? reminderMinutesBefore;
  final String? defaultStartTime;

  Map<String, Object?> toJson() => {
    'title': title,
    'durationMinutes': durationMinutes,
    'calendarId': calendarId,
    'color': color,
    'reminderMinutesBefore': reminderMinutesBefore,
    'defaultStartTime': defaultStartTime,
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
  });

  TaskTemplate.fromDraft(this.id, TaskTemplateDraft draft)
    : super(
        title: draft.title,
        durationMinutes: draft.durationMinutes,
        calendarId: draft.calendarId,
        color: draft.color,
        reminderMinutesBefore: draft.reminderMinutesBefore,
        defaultStartTime: draft.defaultStartTime,
      );

  final String id;

  @override
  Map<String, Object?> toJson() => {'id': id, ...super.toJson()};
}
