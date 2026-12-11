import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takvim_app/models/occurrence.dart';
import 'package:takvim_app/models/task.dart';
import 'package:takvim_app/services/api_exceptions.dart';
import 'package:takvim_app/services/reminder_service.dart';
import 'package:takvim_app/state/calendar_controller.dart';
import 'package:takvim_app/utils/dates.dart';
import 'package:takvim_app/widgets/tally_view.dart';

import 'fake_api.dart';

class _ControlledToggleApi extends FakeCalendarApi {
  _ControlledToggleApi({super.occurrences, this.toggleError, this.pendingToggle});

  ApiException? toggleError;
  Completer<void>? pendingToggle;

  @override
  Future<Task> updateTask(String id, Map<String, Object?> patch) async {
    if (pendingToggle != null) await pendingToggle!.future;
    if (toggleError != null) throw toggleError!;
    return super.updateTask(id, patch);
  }

  @override
  Future<void> modifyOccurrence(
    String taskId,
    String occurrenceDate,
    Map<String, Object?> overrides,
  ) async {
    if (pendingToggle != null) await pendingToggle!.future;
    if (toggleError != null) throw toggleError!;
    return super.modifyOccurrence(taskId, occurrenceDate, overrides);
  }
}

Occurrence _doneOccurrence({
  required String taskId,
  required String title,
  required DateTime start,
  bool isRecurring = false,
}) => Occurrence(
  taskId: taskId,
  occurrenceDate: dateKey(start),
  startAt: start,
  endAt: start.add(const Duration(hours: 1)),
  title: title,
  status: TaskStatus.done,
  priority: 'medium',
  description: null,
  calendarId: 'cal-ders',
  color: null,
  location: null,
  instructor: null,
  reminderMinutesBefore: null,
  isRecurring: isRecurring,
  isModified: false,
);

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  final fixedNow = DateTime(2026, 12, 9, 10, 0);
  final weekStart = startOfWeek(fixedNow);

  testWidgets('görev yoksa boş durum mesajı görünür', (tester) async {
    final api = FakeCalendarApi();
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => fixedNow,
    );
    await controller.start();

    await tester.pumpWidget(
      _wrap(TallyView(controller: controller, weekStart: weekStart, onTapOccurrence: (_) {})),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bu hafta görev yok'), findsOneWidget);
  });

  testWidgets('satırlar saat sırasıyla görünür, hücreye tıklayınca güncelleme çağrısı oluşur', (
    tester,
  ) async {
    final monSpor = occurrence(
      taskId: 't-spor',
      title: 'Spor',
      start: DateTime(weekStart.year, weekStart.month, weekStart.day, 18, 30),
      isRecurring: true,
    );
    final wedSpor = occurrence(
      taskId: 't-spor',
      title: 'Spor',
      start: DateTime(weekStart.year, weekStart.month, weekStart.day + 2, 18, 30),
      isRecurring: true,
    );
    final tueMath = occurrence(
      taskId: 't-mat',
      title: 'Matematik',
      start: DateTime(weekStart.year, weekStart.month, weekStart.day + 1, 9, 0),
    );

    final api = FakeCalendarApi(occurrences: [monSpor, wedSpor, tueMath]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => fixedNow,
    );
    await controller.start();

    Occurrence? tapped;
    await tester.binding.setSurfaceSize(const Size(1000, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(
        TallyView(controller: controller, weekStart: weekStart, onTapOccurrence: (o) => tapped = o),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Matematik'), findsOneWidget);
    expect(find.text('Spor'), findsOneWidget);
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('18:30'), findsOneWidget);
    expect(find.text('0/1'), findsOneWidget);
    expect(find.text('0/2'), findsOneWidget);
    expect(find.text('0/3'), findsOneWidget);

    final mathTop = tester.getTopLeft(find.text('Matematik')).dy;
    final sporTop = tester.getTopLeft(find.text('Spor')).dy;
    expect(mathTop, lessThan(sporTop));

    await tester.tap(find.text('Spor'));
    await tester.pumpAndSettle();
    expect(tapped?.key, monSpor.key);

    await tester.tap(find.byKey(ValueKey('tally-cell-${tueMath.key}')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('update:t-mat:done'));

    await tester.tap(find.byKey(ValueKey('tally-cell-${monSpor.key}')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('modify:t-spor:${monSpor.occurrenceDate}'));
  });

  testWidgets('yapılan hücre işaretli görünür ve sayımlar doğru hesaplanır', (tester) async {
    final monDone = _doneOccurrence(
      taskId: 't-okuma',
      title: 'Okuma',
      start: DateTime(weekStart.year, weekStart.month, weekStart.day, 21, 0),
      isRecurring: true,
    );
    final tueTodo = occurrence(
      taskId: 't-okuma',
      title: 'Okuma',
      start: DateTime(weekStart.year, weekStart.month, weekStart.day + 1, 21, 0),
      isRecurring: true,
    );
    final monTaskDone = _doneOccurrence(
      taskId: 't-tek',
      title: 'Ödev',
      start: DateTime(weekStart.year, weekStart.month, weekStart.day, 14, 0),
    );

    final api = FakeCalendarApi(occurrences: [monDone, tueTodo, monTaskDone]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => fixedNow,
    );
    await controller.start();

    await tester.binding.setSurfaceSize(const Size(900, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(TallyView(controller: controller, weekStart: weekStart, onTapOccurrence: (_) {})),
    );
    await tester.pumpAndSettle();

    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('1/1'), findsOneWidget);
    expect(find.text('2/3'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('tally-cell-${monTaskDone.key}')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('update:t-tek:todo'));
  });

  testWidgets('işlem sürerken yükleniyor görünür, hata olursa SnackBar çıkar', (tester) async {
    final task = occurrence(
      taskId: 't-hata',
      title: 'Fizik',
      start: DateTime(weekStart.year, weekStart.month, weekStart.day, 11, 0),
    );
    final completer = Completer<void>();
    final api = _ControlledToggleApi(
      occurrences: [task],
      pendingToggle: completer,
      toggleError: const ApiException('Güncelleme başarısız'),
    );
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => fixedNow,
    );
    await controller.start();

    await tester.binding.setSurfaceSize(const Size(900, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(TallyView(controller: controller, weekStart: weekStart, onTapOccurrence: (_) {})),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey('tally-cell-${task.key}')));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete();
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Güncelleme başarısız'), findsOneWidget);
  });

  testWidgets('dar ekranda ilk sütun sabit kalır ve günler yatay kaydırılır', (tester) async {
    final sunTask = occurrence(
      taskId: 't-pazar',
      title: 'Haftalık tekrar',
      start: DateTime(weekStart.year, weekStart.month, weekStart.day + 6, 16, 0),
    );
    final api = FakeCalendarApi(occurrences: [sunTask]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => fixedNow,
    );
    await controller.start();

    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(TallyView(controller: controller, weekStart: weekStart, onTapOccurrence: (_) {})),
    );
    await tester.pumpAndSettle();

    final titleBefore = tester.getTopLeft(find.text('Haftalık tekrar')).dx;
    final horizontalScroll = find.byWidgetPredicate(
      (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
    );
    expect(horizontalScroll, findsOneWidget);

    await tester.drag(horizontalScroll, const Offset(-250, 0));
    await tester.pumpAndSettle();

    final titleAfter = tester.getTopLeft(find.text('Haftalık tekrar')).dx;
    expect(titleAfter, equals(titleBefore));

    await tester.tap(find.byKey(ValueKey('tally-cell-${sunTask.key}')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('update:t-pazar:done'));
  });

  testWidgets('çok satırda dikey kaydırma iki sütunu eşzamanlı kaydırır', (tester) async {
    final items = [
      for (var i = 0; i < 15; i++)
        occurrence(
          taskId: 't-$i',
          title: 'Görev $i',
          start: DateTime(
            weekStart.year,
            weekStart.month,
            weekStart.day,
            8 + (i ~/ 2),
            (i % 2) * 30,
          ),
        ),
    ];
    final api = FakeCalendarApi(occurrences: items);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => fixedNow,
    );
    await controller.start();

    await tester.binding.setSurfaceSize(const Size(900, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(TallyView(controller: controller, weekStart: weekStart, onTapOccurrence: (_) {})),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.text('Görev 1'), const Offset(0, -400));
    await tester.pumpAndSettle();

    final lastTitleY = tester.getTopLeft(find.text('Görev 14')).dy;
    final lastCellY = tester.getTopLeft(find.byKey(ValueKey('tally-cell-${items.last.key}'))).dy;
    expect((lastTitleY - lastCellY).abs(), lessThan(20));
  });

  testWidgets('gizlenen takvimin görevleri çeteleden kalkar', (tester) async {
    final item = occurrence(
      taskId: 't-gizli',
      title: 'Ders görevi',
      start: DateTime(weekStart.year, weekStart.month, weekStart.day, 10, 0),
      calendarId: 'cal-ders',
    );
    final api = FakeCalendarApi(occurrences: [item]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => fixedNow,
    );
    await controller.start();

    await tester.pumpWidget(
      _wrap(TallyView(controller: controller, weekStart: weekStart, onTapOccurrence: (_) {})),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ders görevi'), findsOneWidget);

    controller.toggleCalendar('cal-ders');
    await tester.pumpAndSettle();
    expect(find.text('Bu hafta görev yok'), findsOneWidget);
  });

  testWidgets('gece yarısını aşan tekrarlı görev yalnızca başladığı günün hücresine yazılır', (
    tester,
  ) async {
    final night = [
      for (var day = 0; day < 2; day++)
        occurrence(
          taskId: 't-gece',
          title: 'Gece nöbeti',
          start: DateTime(weekStart.year, weekStart.month, weekStart.day + day, 22),
          duration: const Duration(hours: 3),
          isRecurring: true,
        ),
    ];
    final api = FakeCalendarApi(occurrences: night);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => fixedNow,
    );
    addTearDown(controller.dispose);
    await controller.start();

    await tester.binding.setSurfaceSize(const Size(1000, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _wrap(TallyView(controller: controller, weekStart: weekStart, onTapOccurrence: (_) {})),
    );
    await tester.pumpAndSettle();

    expect(find.text('0/2'), findsNWidgets(2));
    expect(find.byKey(ValueKey('tally-cell-${night[1].key}')), findsOneWidget);
  });
}
