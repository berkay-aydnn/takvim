import 'package:flutter/foundation.dart';

import '../config.dart';
import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../models/task.dart';
import '../services/api_exceptions.dart';
import '../services/calendar_api.dart';
import '../services/reminder_service.dart';
import '../utils/dates.dart';

class CalendarController extends ChangeNotifier {
  CalendarController({required this.api, required this.reminders, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _selectedDay = startOfDay((clock ?? DateTime.now)());

  final CalendarApi api;
  final ReminderService reminders;
  final DateTime Function() _clock;

  DateTime _selectedDay;
  List<CalendarLayer> calendars = [];
  List<TaskTemplate> templates = [];
  List<Occurrence> _occurrences = [];
  late DateTime _loadedFrom = weekStart;
  late DateTime _loadedTo = addDays(weekStart, 7);
  final Set<String> hiddenCalendarIds = {};
  bool loading = false;
  String? error;
  int _latestRequest = 0;

  DateTime get selectedDay => _selectedDay;
  DateTime get weekStart => startOfWeek(_selectedDay);
  DateTime get now => _clock();
  bool get showsToday => isSameDay(_selectedDay, now);

  List<DateTime> get weekDays => [for (var i = 0; i < 7; i++) addDays(weekStart, i)];

  List<Occurrence> get visibleOccurrences =>
      _occurrences.where((o) => !hiddenCalendarIds.contains(o.calendarId)).toList();

  List<Occurrence> occurrencesOn(DateTime day) {
    final from = startOfDay(day);
    final to = addDays(from, 1);
    return visibleOccurrences.where((o) => o.touches(from, to)).toList();
  }

  CalendarLayer? calendarOf(String id) {
    for (final c in calendars) {
      if (c.id == id) return c;
    }
    return null;
  }

  String colorHexOf(Occurrence o) => o.color ?? calendarOf(o.calendarId)?.color ?? '#888780';

  Future<void> start() async {
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([api.fetchCalendars(), api.fetchTemplates()]);
      calendars = results[0] as List<CalendarLayer>;
      templates = results[1] as List<TaskTemplate>;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return;
    }
    await refresh();
  }

  Future<void> refresh() async {
    final requestId = ++_latestRequest;
    final from = _loadedFrom;
    final to = _loadedTo;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await api.fetchOccurrences(from, to);
      if (requestId != _latestRequest) return;
      _occurrences = result;
    } on ApiException catch (e) {
      if (requestId == _latestRequest) error = e.message;
    } finally {
      if (requestId == _latestRequest) {
        loading = false;
        notifyListeners();
      }
    }
    await _syncReminders();
  }

  void selectDay(DateTime day) {
    _selectedDay = startOfDay(day);
    final from = weekStart;
    final to = addDays(from, 7);
    if (from.isBefore(_loadedFrom) || to.isAfter(_loadedTo)) {
      _loadedFrom = from;
      _loadedTo = to;
      refresh();
    } else {
      notifyListeners();
    }
  }

  void showRange(DateTime from, DateTime to) {
    if (!from.isBefore(_loadedFrom) && !to.isAfter(_loadedTo)) return;
    _loadedFrom = addDays(startOfWeek(from), -7);
    _loadedTo = addDays(startOfWeek(to), 14);
    refresh();
  }

  void stepWeek(int direction) => selectDay(addDays(_selectedDay, 7 * direction));

  void goToToday() => selectDay(now);

  Future<void> reloadTemplates() async {
    templates = await api.fetchTemplates();
    notifyListeners();
  }

  Future<void> setDone(Occurrence o, bool done) async {
    final status = done ? TaskStatus.done : TaskStatus.todo;
    if (!o.isRecurring) {
      await api.updateTask(o.taskId, {'status': status.value});
    } else {
      await api.modifyOccurrence(o.taskId, o.occurrenceDate, {
        if (o.isModified) ...{
          'title': o.title,
          'startAt': o.startAt.toUtc().toIso8601String(),
          'endAt': o.endAt.toUtc().toIso8601String(),
        },
        'status': status.value,
      });
    }
    await refresh();
  }

  Future<void> moveOccurrence(Occurrence o, DateTime newStart) async {
    final newEnd = newStart.add(o.duration);
    final startAt = newStart.toUtc().toIso8601String();
    final endAt = newEnd.toUtc().toIso8601String();
    if (!o.isRecurring) {
      await api.updateTask(o.taskId, {'startAt': startAt, 'endAt': endAt});
    } else {
      await api.modifyOccurrence(o.taskId, o.occurrenceDate, {
        'title': o.title,
        'startAt': startAt,
        'endAt': endAt,
        'status': o.status.value,
      });
    }
    await refresh();
  }

  Future<void> addFromTemplate(TaskTemplate template, DateTime start) async {
    await api.createTask(
      TaskInput(
        title: template.title,
        description: null,
        startAt: start,
        endAt: start.add(Duration(minutes: template.durationMinutes)),
        timezone: reminders.timezone,
        calendarId: template.calendarId,
        color: template.color,
        location: null,
        instructor: null,
        reminderMinutesBefore: template.reminderMinutesBefore,
        recurrence: null,
      ),
    );
    await refresh();
  }

  void toggleCalendar(String id) {
    if (!hiddenCalendarIds.remove(id)) hiddenCalendarIds.add(id);
    notifyListeners();
  }

  Future<void> _syncReminders() async {
    try {
      final from = now;
      final upcoming = await api.fetchOccurrences(from, from.add(reminderLookahead));
      await reminders.schedule(upcoming);
    } catch (e) {
      debugPrint('Hatırlatıcılar kurulamadı: $e');
    }
  }
}
