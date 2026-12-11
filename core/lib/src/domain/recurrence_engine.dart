import 'package:timezone/timezone.dart' as tz;

import '../models/occurrence.dart';
import '../models/task.dart';
import 'local_date.dart';

class RecurrenceEngine {
  const RecurrenceEngine({this.maxIterations = 20000});

  final int maxIterations;

  Iterable<tz.TZDateTime> startTimes(Task task) sync* {
    final location = tz.getLocation(task.timezone);
    final first = tz.TZDateTime.from(task.startAt, location);
    final rule = task.recurrence;
    if (rule == null) {
      yield first;
      return;
    }

    final firstDay = LocalDate(first.year, first.month, first.day);
    tz.TZDateTime at(LocalDate day) => tz.TZDateTime(
      location,
      day.year,
      day.month,
      day.day,
      first.hour,
      first.minute,
      first.second,
    );

    switch (rule.frequency) {
      case Frequency.daily:
        for (var offset = 0; ; offset += rule.interval) {
          yield at(firstDay.addDays(offset));
        }
      case Frequency.weekly:
        final codes = (rule.byWeekday == null || rule.byWeekday!.isEmpty)
            ? [firstDay.weekdayCode]
            : rule.byWeekday!;
        for (var week = firstDay.startOfWeek; ; week = week.addDays(7 * rule.interval)) {
          for (var i = 0; i < 7; i++) {
            final day = week.addDays(i);
            if (!day.isBefore(firstDay) && codes.contains(day.weekdayCode)) {
              yield at(day);
            }
          }
        }
      case Frequency.monthly:
        final dayOfMonth = first.day;
        for (var offset = 0; ; offset += rule.interval) {
          final monthStart = LocalDate(first.year, first.month + offset, 1);
          if (dayOfMonth <= LocalDate.daysInMonth(monthStart.year, monthStart.month)) {
            yield at(LocalDate(monthStart.year, monthStart.month, dayOfMonth));
          }
        }
    }
  }

  List<Occurrence> expand(
    Task task,
    List<RecurrenceException> exceptions,
    DateTime from,
    DateTime to,
  ) {
    final byDate = {for (final e in exceptions) e.occurrenceDate: e};
    final until = task.recurrence?.until;
    final result = <Occurrence>[];
    final visited = <LocalDate>{};
    var count = 0;

    void add(LocalDate day, DateTime start, DateTime end, RecurrenceException? exception) {
      final occurrence = _build(task, day, start, end, exception);
      if (occurrence.startAt.isBefore(to) && occurrence.endAt.isAfter(from)) {
        result.add(occurrence);
      }
    }

    for (final start in startTimes(task)) {
      if (++count > maxIterations) break;
      if (!start.isBefore(to)) break;
      final day = LocalDate(start.year, start.month, start.day);
      if (until != null && day.isAfter(until)) break;
      visited.add(day);
      final exception = byDate[day];
      if (exception?.type == ExceptionType.cancelled) continue;
      final end = start.add(task.duration);
      if (exception == null && !end.isAfter(from)) continue;
      add(day, start.toUtc(), end.toUtc(), exception);
    }

    for (final exception in exceptions) {
      final day = exception.occurrenceDate;
      if (exception.type != ExceptionType.modified || visited.contains(day)) continue;
      if (!occursOn(task, day)) continue;
      final start = baseStartOn(task, day);
      add(day, start, start.add(task.duration), exception);
    }
    return result;
  }

  DateTime baseStartOn(Task task, LocalDate day) {
    final first = tz.TZDateTime.from(task.startAt, tz.getLocation(task.timezone));
    return tz.TZDateTime(
      first.location,
      day.year,
      day.month,
      day.day,
      first.hour,
      first.minute,
      first.second,
    ).toUtc();
  }

  bool occursOn(Task task, LocalDate date) {
    if (task.recurrence == null) return false;
    final until = task.recurrence!.until;
    if (until != null && date.isAfter(until)) return false;
    var count = 0;
    for (final start in startTimes(task)) {
      if (++count > maxIterations) return false;
      final day = LocalDate(start.year, start.month, start.day);
      if (day == date) return true;
      if (day.isAfter(date)) return false;
    }
    return false;
  }

  Occurrence _build(
    Task task,
    LocalDate day,
    DateTime start,
    DateTime end,
    RecurrenceException? exception,
  ) {
    final overrides = exception?.type == ExceptionType.modified ? exception!.overrides : null;
    return Occurrence(
      task: task,
      occurrenceDate: day,
      startAt: overrides?.startAt ?? start,
      endAt: overrides?.endAt ?? end,
      title: overrides?.title ?? task.title,
      status: overrides?.status ?? task.status,
      isModified: exception?.type == ExceptionType.modified,
    );
  }
}
