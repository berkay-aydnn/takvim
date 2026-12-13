import 'package:timezone/timezone.dart' as tz;

import '../api/api_exception.dart';
import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../models/task.dart';
import 'local_date.dart';
import 'time_format.dart';

final _colorPattern = RegExp(r'^#[0-9A-Fa-f]{6}$');

final _localTimePattern = RegExp(r'^(?:[01][0-9]|2[0-3]):[0-5][0-9]$');

class TaskValidator {
  TaskValidator({required this.calendarIds});

  final Set<String> calendarIds;

  TaskDraft parseDraft(Map<String, Object?> json) {
    final errors = <String, String>{};

    final title = _string(json, 'title', errors);
    if (title == null || title.trim().isEmpty) {
      errors['title'] = 'Başlık boş olamaz';
    } else if (title.trim().length > 200) {
      errors['title'] = 'Başlık en fazla 200 karakter olabilir';
    }

    final startAt = parseInstant(json['startAt']);
    if (startAt == null) errors['startAt'] = 'Geçersiz başlangıç zamanı';
    final endAt = parseInstant(json['endAt']);
    if (endAt == null) {
      errors['endAt'] = 'Geçersiz bitiş zamanı';
    } else if (startAt != null && !endAt.isAfter(startAt)) {
      errors['endAt'] = 'Bitiş, başlangıçtan sonra olmalı';
    }

    final timezone = json['timezone'];
    if (timezone is! String || !_isKnownTimezone(timezone)) {
      errors['timezone'] = 'Geçersiz saat dilimi';
    }

    final status = json['status'] ?? TaskStatus.todo;
    if (status is! String || !TaskStatus.all.contains(status)) {
      errors['status'] = 'Geçersiz durum';
    }

    final priority = json['priority'] ?? TaskPriority.medium;
    if (priority is! String || !TaskPriority.all.contains(priority)) {
      errors['priority'] = 'Geçersiz öncelik';
    }

    final calendarId = json['calendarId'];
    if (calendarId is! String || !calendarIds.contains(calendarId)) {
      errors['calendarId'] = 'Takvim bulunamadı';
    }

    final color = json['color'];
    if (color != null && (color is! String || !_colorPattern.hasMatch(color))) {
      errors['color'] = 'Renk #RRGGBB biçiminde olmalı';
    }

    final reminder = json['reminderMinutesBefore'];
    if (reminder != null && (reminder is! int || reminder < 0)) {
      errors['reminderMinutesBefore'] = 'Hatırlatma süresi 0 veya pozitif tam sayı olmalı';
    }

    final description = _optionalText(json, 'description', errors);
    final location = _optionalText(json, 'location', errors);
    final instructor = _optionalText(json, 'instructor', errors);

    Recurrence? recurrence;
    final rawRecurrence = json['recurrence'];
    if (rawRecurrence != null) {
      if (rawRecurrence is! Map<String, Object?>) {
        errors['recurrence'] = 'Geçersiz tekrar kuralı';
      } else {
        recurrence = _parseRecurrence(rawRecurrence, errors);
        final firstDay = _firstLocalDay(startAt, timezone);
        if (recurrence?.until != null &&
            firstDay != null &&
            recurrence!.until!.isBefore(firstDay)) {
          errors['until'] = 'Bitiş tarihi, ilk günden önce olamaz';
        }
      }
    }

    if (errors.isNotEmpty) throw ApiException.validation(errors);

    return TaskDraft(
      title: title!.trim(),
      description: description,
      startAt: startAt!,
      endAt: endAt!,
      timezone: timezone as String,
      status: status as String,
      priority: priority as String,
      calendarId: calendarId as String,
      color: color as String?,
      location: location,
      instructor: instructor,
      reminderMinutesBefore: reminder as int?,
      recurrence: recurrence,
    );
  }

  TaskTemplateDraft parseTemplateDraft(Map<String, Object?> json) {
    final errors = <String, String>{};
    final title = _string(json, 'title', errors)?.trim();
    if (title == null || title.isEmpty) {
      errors.putIfAbsent('title', () => 'Başlık boş olamaz');
    } else if (title.runes.length > 60) {
      errors['title'] = 'Başlık en fazla 60 karakter olabilir';
    }

    final duration = json['durationMinutes'];
    if (duration is! int || duration < 5 || duration > 1440) {
      errors['durationMinutes'] = 'Süre 5 ile 1440 dakika arasında bir tam sayı olmalı';
    }

    final calendarId = json['calendarId'];
    if (calendarId is! String || !calendarIds.contains(calendarId)) {
      errors['calendarId'] = 'Takvim bulunamadı';
    }

    final color = json['color'];
    if (color != null && (color is! String || !_colorPattern.hasMatch(color))) {
      errors['color'] = 'Renk #RRGGBB biçiminde olmalı';
    }

    final reminder = json['reminderMinutesBefore'];
    if (reminder != null && (reminder is! int || reminder < 0)) {
      errors['reminderMinutesBefore'] = 'Hatırlatma süresi 0 veya pozitif tam sayı olmalı';
    }

    final defaultStartTime = json['defaultStartTime'];
    if (defaultStartTime != null &&
        (defaultStartTime is! String || !_localTimePattern.hasMatch(defaultStartTime))) {
      errors['defaultStartTime'] = 'Başlangıç saati HH:mm biçiminde olmalı';
    }

    final description = _optionalText(json, 'description', errors);
    final location = _optionalText(json, 'location', errors);
    final instructor = _optionalText(json, 'instructor', errors);

    final subTemplates = _parseSubTemplates(
      json['subTemplates'],
      defaultDuration: duration is int && duration >= 5 && duration <= 1440 ? duration : 60,
      errors: errors,
    );

    if (errors.isNotEmpty) throw ApiException.validation(errors);

    return TaskTemplateDraft(
      title: title!,
      durationMinutes: duration as int,
      calendarId: calendarId as String,
      color: color as String?,
      reminderMinutesBefore: reminder as int?,
      defaultStartTime: defaultStartTime as String?,
      description: description,
      location: location,
      instructor: instructor,
      subTemplates: subTemplates,
    );
  }

  List<TaskSubTemplate> _parseSubTemplates(
    Object? raw, {
    required int defaultDuration,
    required Map<String, String> errors,
  }) {
    if (raw == null) return const [];
    if (raw is! List) {
      errors['subTemplates'] = 'Alt şablonlar bir liste olmalı';
      return const [];
    }
    if (raw.length > TaskSubTemplate.limit) {
      errors['subTemplates'] = 'Bir şablonda en fazla ${TaskSubTemplate.limit} alt şablon olabilir';
      return const [];
    }

    final result = <TaskSubTemplate>[];
    final seenIds = <String>{};
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map) {
        errors['subTemplates'] = 'Alt şablon kaydı nesne olmalı';
        return const [];
      }
      final map = item.cast<String, Object?>();
      final subErrors = <String, String>{};
      final rawId = _string(map, 'id', subErrors)?.trim();
      var id = (rawId == null || rawId.isEmpty) ? 'sub-${i + 1}' : rawId;
      while (!seenIds.add(id)) {
        id = '$id-${seenIds.length}';
      }

      final title = _string(map, 'title', subErrors)?.trim();
      if (title == null || title.isEmpty) {
        subErrors.putIfAbsent('title', () => 'Alt şablon başlığı boş olamaz');
      } else if (title.runes.length > 60) {
        subErrors['title'] = 'Alt şablon başlığı en fazla 60 karakter olabilir';
      }

      final duration = map['durationMinutes'] ?? defaultDuration;
      if (duration is! int || duration < 5 || duration > 1440) {
        subErrors['durationMinutes'] = 'Süre 5 ile 1440 dakika arasında bir tam sayı olmalı';
      }

      final color = map['color'];
      if (color != null && (color is! String || !_colorPattern.hasMatch(color))) {
        subErrors['color'] = 'Renk #RRGGBB biçiminde olmalı';
      }

      final reminder = map['reminderMinutesBefore'];
      if (reminder != null && (reminder is! int || reminder < 0)) {
        subErrors['reminderMinutesBefore'] = 'Hatırlatma süresi 0 veya pozitif tam sayı olmalı';
      }

      final defaultStartTime = map['defaultStartTime'];
      if (defaultStartTime != null &&
          (defaultStartTime is! String || !_localTimePattern.hasMatch(defaultStartTime))) {
        subErrors['defaultStartTime'] = 'Başlangıç saati HH:mm biçiminde olmalı';
      }

      final description = _optionalText(map, 'description', subErrors);
      final location = _optionalText(map, 'location', subErrors);
      final instructor = _optionalText(map, 'instructor', subErrors);

      if (subErrors.isNotEmpty) {
        errors['subTemplates'] = subErrors.values.first;
        continue;
      }

      result.add(
        TaskSubTemplate(
          id: id,
          title: title!,
          durationMinutes: duration as int,
          color: color as String?,
          description: description,
          location: location,
          instructor: instructor,
          reminderMinutesBefore: reminder as int?,
          defaultStartTime: defaultStartTime as String?,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  static OccurrenceOverrides? parseOverrides(String type, Object? raw, Map<String, String> errors) {
    if (type == ExceptionType.cancelled) return null;
    if (raw is! Map<String, Object?> || raw.isEmpty) {
      errors['overrides'] = 'Değiştirilecek en az bir alan gönderilmeli';
      return null;
    }
    final unknown = raw.keys.where((k) => !OccurrenceOverrides.allowedKeys.contains(k));
    if (unknown.isNotEmpty) {
      errors['overrides'] = 'İzin verilmeyen alan: ${unknown.join(', ')}';
      return null;
    }

    String? title;
    if (raw.containsKey('title')) {
      final value = raw['title'];
      if (value is! String || value.trim().isEmpty || value.trim().length > 200) {
        errors['title'] = 'Başlık boş olamaz';
      } else {
        title = value.trim();
      }
    }

    DateTime? startAt;
    if (raw.containsKey('startAt')) {
      startAt = parseInstant(raw['startAt']);
      if (startAt == null) errors['startAt'] = 'Geçersiz başlangıç zamanı';
    }

    DateTime? endAt;
    if (raw.containsKey('endAt')) {
      endAt = parseInstant(raw['endAt']);
      if (endAt == null) errors['endAt'] = 'Geçersiz bitiş zamanı';
    }

    String? status;
    if (raw.containsKey('status')) {
      final value = raw['status'];
      if (value is! String || !TaskStatus.all.contains(value)) {
        errors['status'] = 'Geçersiz durum';
      } else {
        status = value;
      }
    }

    return OccurrenceOverrides(title: title, startAt: startAt, endAt: endAt, status: status);
  }

  Recurrence? _parseRecurrence(Map<String, Object?> raw, Map<String, String> errors) {
    final frequency = raw['frequency'];
    if (frequency is! String || !Frequency.all.contains(frequency)) {
      errors['recurrence'] = 'Tekrar birimi daily, weekly veya monthly olmalı';
      return null;
    }

    final interval = raw['interval'] ?? 1;
    if (interval is! int || interval < 1) {
      errors['recurrence'] = 'Tekrar aralığı en az 1 olmalı';
      return null;
    }

    List<String>? byWeekday;
    final rawWeekdays = raw['byWeekday'];
    if (frequency == Frequency.weekly && rawWeekdays != null) {
      if (rawWeekdays is! List ||
          rawWeekdays.any((d) => d is! String || !LocalDate.weekdayCodes.contains(d))) {
        errors['recurrence'] = 'Geçersiz hafta günü';
        return null;
      }
      if (rawWeekdays.isEmpty) {
        errors['recurrence'] = 'Haftalık tekrarda en az bir gün seçilmeli';
        return null;
      }
      byWeekday = List.unmodifiable(LocalDate.weekdayCodes.where(rawWeekdays.contains));
    }

    LocalDate? until;
    final rawUntil = raw['until'];
    if (rawUntil != null) {
      until = rawUntil is String ? LocalDate.tryParse(rawUntil) : null;
      if (until == null) {
        errors['until'] = 'Bitiş tarihi YYYY-AA-GG biçiminde olmalı';
        return null;
      }
    }

    return Recurrence(frequency: frequency, interval: interval, byWeekday: byWeekday, until: until);
  }

  String? _string(Map<String, Object?> json, String key, Map<String, String> errors) {
    final value = json[key];
    if (value == null) return null;
    if (value is! String) {
      errors[key] = 'Metin olmalı';
      return null;
    }
    return value;
  }

  String? _optionalText(Map<String, Object?> json, String key, Map<String, String> errors) {
    final value = _string(json, key, errors)?.trim();
    return (value == null || value.isEmpty) ? null : value;
  }

  static bool _isKnownTimezone(String name) {
    try {
      tz.getLocation(name);
      return true;
    } on tz.LocationNotFoundException {
      return false;
    }
  }

  static LocalDate? _firstLocalDay(DateTime? startAt, Object? timezone) {
    if (startAt == null || timezone is! String || !_isKnownTimezone(timezone)) return null;
    final local = tz.TZDateTime.from(startAt, tz.getLocation(timezone));
    return LocalDate(local.year, local.month, local.day);
  }
}
