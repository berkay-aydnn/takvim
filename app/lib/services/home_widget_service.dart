import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../utils/dates.dart';

abstract interface class HomeWidgetService {
  Future<void> update({
    required List<Occurrence> upcoming,
    required List<CalendarLayer> calendars,
    required DateTime now,
  });
}

class NoopHomeWidgetService implements HomeWidgetService {
  const NoopHomeWidgetService();

  @override
  Future<void> update({
    required List<Occurrence> upcoming,
    required List<CalendarLayer> calendars,
    required DateTime now,
  }) async {}
}

class AndroidHomeWidgetService implements HomeWidgetService {
  AndroidHomeWidgetService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'com.berkay.takvim_mobile/widget';

  final MethodChannel _channel;

  @override
  Future<void> update({
    required List<Occurrence> upcoming,
    required List<CalendarLayer> calendars,
    required DateTime now,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;
    final payload = buildWidgetPayload(upcoming: upcoming, calendars: calendars, now: now);
    try {
      await _channel.invokeMethod<void>('updateWidget', {'payload': jsonEncode(payload)});
    } on MissingPluginException {
      // Widget kanalı mevcut değilse sessizce geç.
    } on PlatformException catch (error) {
      debugPrint('Ana ekran widget güncellenemedi: ${error.message}');
    }
  }
}

Map<String, Object?> buildWidgetPayload({
  required List<Occurrence> upcoming,
  required List<CalendarLayer> calendars,
  required DateTime now,
}) {
  final calendarMap = {for (final c in calendars) c.id: c};
  final today = startOfDay(now);
  final tomorrow = addDays(today, 1);

  final filtered = upcoming
      .where((o) => o.endAt.isAfter(today))
      .toList()
    ..sort((a, b) => a.startAt.compareTo(b.startAt));

  final visible = filtered.take(20).toList();
  final todayCount = visible.where((o) => o.touches(today, tomorrow) && !o.isDone).length;

  final items = [
    for (final o in visible)
      {
        'title': o.title,
        'timeLabel': _formatWidgetTime(o, today, tomorrow),
        'subtitle': _formatWidgetSubtitle(o, calendarMap[o.calendarId]),
        'colorHex': o.color ?? calendarMap[o.calendarId]?.color ?? '#7F77DD',
        'isDone': o.isDone,
        'isToday': o.touches(today, tomorrow),
      },
  ];

  final countLabel = todayCount > 0
      ? 'Bugün $todayCount görev'
      : (items.isEmpty ? 'Plan yok' : '${items.length} yaklaşan');

  return {
    'dateLabel': formatDayTitle(now),
    'countLabel': countLabel,
    'updatedAt': now.toUtc().toIso8601String(),
    'items': items,
  };
}

String _formatWidgetTime(Occurrence o, DateTime today, DateTime tomorrow) {
  final range = '${formatTime(o.startAt)}–${formatTime(o.endAt)}';
  if (isSameDay(o.startAt, today)) return range;
  if (isSameDay(o.startAt, tomorrow)) return 'Yarın · $range';
  return '${formatWeekdayShort(o.startAt)} ${o.startAt.day} ${formatMonthShort(o.startAt)} · ${formatTime(o.startAt)}';
}

String _formatWidgetSubtitle(Occurrence o, CalendarLayer? calendar) {
  final details = [?o.location, ?o.instructor];
  if (details.isNotEmpty) return details.join(' · ');
  return calendar?.name ?? '';
}
