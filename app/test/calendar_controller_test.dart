import 'package:flutter_test/flutter_test.dart';
import 'package:takvim_app/services/api_exceptions.dart';
import 'package:takvim_app/services/reminder_service.dart';
import 'package:takvim_app/state/calendar_controller.dart';

import 'fake_api.dart';

void main() {
  final today = DateTime(2026, 11, 27, 10);

  CalendarController build(FakeCalendarApi api) =>
      CalendarController(api: api, reminders: const NoopReminderService(), clock: () => today);

  test('start takvimleri ve haftanın görevlerini yükler', () async {
    final api = FakeCalendarApi(
      occurrences: [
        occurrence(start: DateTime(2026, 11, 27, 9)),
        occurrence(taskId: 't2', start: DateTime(2026, 11, 25, 9)),
        occurrence(taskId: 't3', start: DateTime(2026, 12, 5, 9)),
      ],
    );
    final controller = build(api);
    await controller.start();

    expect(controller.calendars, hasLength(2));
    expect(controller.visibleOccurrences, hasLength(2));
    expect(controller.occurrencesOn(today), hasLength(1));
    expect(controller.error, isNull);
  });

  test('gizlenen takvimin görevleri görünmez', () async {
    final api = FakeCalendarApi(
      occurrences: [
        occurrence(start: DateTime(2026, 11, 27, 9)),
        occurrence(taskId: 't2', start: DateTime(2026, 11, 27, 12), calendarId: 'cal-kisisel'),
      ],
    );
    final controller = build(api);
    await controller.start();
    controller.toggleCalendar('cal-ders');
    expect(controller.occurrencesOn(today).map((o) => o.taskId), ['t2']);
  });

  test('aynı hafta içinde gün seçmek yeni istek atmaz, hafta değişince atar', () async {
    final api = FakeCalendarApi();
    final controller = build(api);
    await controller.start();
    final before = api.calls.where((c) => c == 'occurrences').length;

    controller.selectDay(DateTime(2026, 11, 29));
    expect(api.calls.where((c) => c == 'occurrences').length, before);

    controller.stepWeek(1);
    await Future<void>.delayed(Duration.zero);
    expect(api.calls.where((c) => c == 'occurrences').length, greaterThan(before));
    expect(controller.weekStart, DateTime(2026, 11, 30));
  });

  test('gece yarısını aşan görev iki günde de görünür', () async {
    final api = FakeCalendarApi(
      occurrences: [
        occurrence(start: DateTime(2026, 11, 27, 22), duration: const Duration(hours: 8)),
      ],
    );
    final controller = build(api);
    await controller.start();
    expect(controller.occurrencesOn(DateTime(2026, 11, 27)), hasLength(1));
    expect(controller.occurrencesOn(DateTime(2026, 11, 28)), hasLength(1));
  });

  test('sunucuya ulaşılamazsa hata mesajı tutulur', () async {
    final api = FakeCalendarApi(failWith: const NetworkException());
    final controller = build(api);
    await controller.start();
    expect(controller.error, const NetworkException().message);
  });
}
