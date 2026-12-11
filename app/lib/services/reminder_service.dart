import 'dart:async';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/occurrence.dart';
import '../utils/dates.dart';

abstract interface class ReminderService {
  String get timezone;
  Future<void> init();
  Future<void> schedule(List<Occurrence> upcoming);
}

class NoopReminderService implements ReminderService {
  const NoopReminderService({this.timezone = 'Europe/Istanbul'});

  @override
  final String timezone;

  @override
  Future<void> init() async {}

  @override
  Future<void> schedule(List<Occurrence> upcoming) async {}
}

class LocalReminderService implements ReminderService {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _timers = <Timer>[];
  String _timezone = 'UTC';
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'reminders',
      'Hatırlatıcılar',
      channelDescription: 'Görev başlamadan önce gelen hatırlatmalar',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
    linux: LinuxNotificationDetails(),
  );

  @override
  String get timezone => _timezone;

  @override
  Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      _timezone = (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.setLocalLocation(tz.getLocation(_timezone));
    } catch (_) {
      _timezone = 'UTC';
    }

    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
          linux: LinuxInitializationSettings(defaultActionName: 'Aç'),
        ),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  @override
  Future<void> schedule(List<Occurrence> upcoming) async {
    if (!_ready) return;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    if (!Platform.isLinux) await _plugin.cancelAll();
    final now = DateTime.now();
    for (final occurrence in upcoming) {
      final minutes = occurrence.reminderMinutesBefore;
      if (minutes == null || occurrence.isDone) continue;
      final fireAt = occurrence.startAt.subtract(Duration(minutes: minutes));
      if (!fireAt.isAfter(now)) continue;
      final id = occurrence.key.hashCode & 0x7fffffff;
      final title = occurrence.title;
      final body = '${formatTime(occurrence.startAt)} · ${reminderLabel(minutes)}';
      if (Platform.isLinux) {
        _timers.add(
          Timer(fireAt.difference(now), () {
            _plugin.show(id: id, title: title, body: body, notificationDetails: _details);
          }),
        );
        continue;
      }
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: tz.TZDateTime.from(fireAt, tz.local),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
      );
    }
  }
}
