import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:takvim_app/models/occurrence.dart';
import 'package:takvim_app/models/task.dart';
import 'package:takvim_app/utils/colors.dart';
import 'package:takvim_app/utils/dates.dart';
import 'package:takvim_app/utils/recurrence_text.dart';

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  test('Occurrence JSON ayrıştırılır ve yerel saate çevrilir', () {
    final o = Occurrence.fromJson({
      'taskId': 't1',
      'occurrenceDate': '2026-12-03',
      'startAt': '2026-12-03T06:00:00Z',
      'endAt': '2026-12-03T07:30:00Z',
      'title': 'Toplantı',
      'status': 'done',
      'priority': 'high',
      'description': null,
      'calendarId': 'cal-is',
      'color': '#F0997B',
      'location': null,
      'instructor': null,
      'reminderMinutesBefore': 15,
      'isRecurring': true,
      'isModified': false,
    });
    expect(o.isDone, isTrue);
    expect(o.startAt.isUtc, isFalse);
    expect(o.duration, const Duration(minutes: 90));
    expect(o.key, 't1|2026-12-03');
  });

  test('TaskInput UTC zaman ve tekrar kuralı gönderir', () {
    final input = TaskInput(
      title: 'Ders',
      description: null,
      startAt: DateTime.utc(2026, 12, 1, 6),
      endAt: DateTime.utc(2026, 12, 1, 7),
      timezone: 'Europe/Istanbul',
      calendarId: 'cal-ders',
      color: null,
      location: null,
      instructor: null,
      reminderMinutesBefore: null,
      recurrence: const Recurrence(frequency: Frequency.weekly, byWeekday: ['MO']),
    );
    final json = input.toJson();
    expect(json['startAt'], '2026-12-01T06:00:00.000Z');
    expect((json['recurrence'] as Map)['frequency'], 'weekly');
  });

  test('tarih yardımcıları', () {
    expect(startOfWeek(DateTime(2026, 11, 27)), DateTime(2026, 11, 23));
    expect(dateKey(DateTime(2026, 1, 5)), '2026-01-05');
    expect(weekdayCodeOf(DateTime(2026, 11, 29)), 'SU');
    expect(formatDuration(const Duration(minutes: 130)), '2 sa 10 dk');
    expect(formatDuration(const Duration(minutes: 1500)), '1 gün 1 sa');
    expect(reminderLabel(0), 'Tam vaktinde');
  });

  test('tekrar metni', () {
    const rule = Recurrence(
      frequency: Frequency.weekly,
      byWeekday: ['MO', 'WE'],
      until: '2027-01-31',
    );
    expect(
      describeRecurrence(rule, DateTime(2026, 12, 1)),
      'Her hafta Pzt, Çar · bitiş 31 Ocak 2027',
    );
    const monthly = Recurrence(frequency: Frequency.monthly, interval: 2);
    expect(describeRecurrence(monthly, DateTime(2026, 12, 15)), '2 ayda bir, ayın 15. günü');
  });

  test('renk ayrıştırma ve okunur yazı rengi', () {
    expect(parseHexColor('#FFFFFF').toARGB32(), 0xFFFFFFFF);
    expect(parseHexColor('bozuk'), fallbackColor);
    expect(readableOn(parseHexColor('#FFFFFF')), isNot(parseHexColor('#FFFFFF')));
  });
}
