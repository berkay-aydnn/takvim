import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takvim_app/models/calendar_layer.dart';
import 'package:takvim_app/models/occurrence.dart';
import 'package:takvim_app/services/reminder_service.dart';
import 'package:takvim_app/state/calendar_controller.dart';
import 'package:takvim_app/widgets/time_grid.dart';

import 'fake_api.dart';

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  final wednesday = DateTime(2026, 12, 9);
  final clockNow = DateTime(2026, 12, 9, 10, 0);

  Future<void> setWideScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('görevi uzun basıp aşağı sürükleyince onMoveOccurrence yeni saatle çağrılır', (
    tester,
  ) async {
    await setWideScreen(tester);
    final task = occurrence(title: 'Matematik', start: wednesday.add(const Duration(hours: 9)));
    final api = FakeCalendarApi(occurrences: [task]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => clockNow,
    );
    await controller.start();

    Occurrence? moved;
    DateTime? movedStart;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimeGrid(
            controller: controller,
            onTapOccurrence: (_) {},
            onTapSlot: (_) {},
            onFirstDayChanged: (_) {},
            onMoveOccurrence: (o, newStart) async {
              moved = o;
              movedStart = newStart;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tileCenter = tester.getCenter(find.text('Matematik'));
    final gesture = await tester.startGesture(tileCenter);
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.moveBy(const Offset(0, 2 * hourHeight));
    await tester.pump();

    expect(find.text('11:00–12:00'), findsOneWidget);

    await gesture.up();
    await tester.pumpAndSettle();

    expect(moved?.taskId, task.taskId);
    expect(movedStart, DateTime(2026, 12, 9, 11, 0));
  });

  testWidgets('görevi yatayda sonraki güne sürükleyince onMoveOccurrence yeni günle çağrılır', (
    tester,
  ) async {
    await setWideScreen(tester);
    final task = occurrence(title: 'Fizik', start: wednesday.add(const Duration(hours: 9)));
    final api = FakeCalendarApi(occurrences: [task]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => clockNow,
    );
    await controller.start();

    DateTime? movedStart;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimeGrid(
            controller: controller,
            onTapOccurrence: (_) {},
            onTapSlot: (_) {},
            onFirstDayChanged: (_) {},
            onMoveOccurrence: (_, newStart) async {
              movedStart = newStart;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    const columnWidth = (1400 - 56) / 7;
    final tileCenter = tester.getCenter(find.text('Fizik'));
    final gesture = await tester.startGesture(tileCenter);
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.moveBy(const Offset(columnWidth, hourHeight));
    await tester.pump();

    expect(find.text('10:00–11:00'), findsOneWidget);

    await gesture.up();
    await tester.pumpAndSettle();

    expect(movedStart, DateTime(2026, 12, 10, 10, 0));
  });

  testWidgets('görev aynı saate bırakılınca onMoveOccurrence çağrılmaz', (tester) async {
    await setWideScreen(tester);
    final task = occurrence(title: 'Kimya', start: wednesday.add(const Duration(hours: 9)));
    final api = FakeCalendarApi(occurrences: [task]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => clockNow,
    );
    await controller.start();

    var called = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimeGrid(
            controller: controller,
            onTapOccurrence: (_) {},
            onTapSlot: (_) {},
            onFirstDayChanged: (_) {},
            onMoveOccurrence: (_, _) async {
              called = true;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tileCenter = tester.getCenter(find.text('Kimya'));
    final gesture = await tester.startGesture(tileCenter);
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.moveBy(const Offset(0, 2));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(called, isFalse);
  });

  testWidgets('gün aşan görev sonraki günden sürüklenince gerçek startAt farkıyla taşınır', (
    tester,
  ) async {
    await setWideScreen(tester);
    final task = occurrence(
      title: 'Gece Nöbeti',
      start: DateTime(2026, 12, 8, 22, 0),
      duration: const Duration(hours: 14),
    );
    final api = FakeCalendarApi(occurrences: [task]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => clockNow,
    );
    await controller.start();

    DateTime? movedStart;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimeGrid(
            controller: controller,
            onTapOccurrence: (_) {},
            onTapSlot: (_) {},
            onFirstDayChanged: (_) {},
            onMoveOccurrence: (_, newStart) async {
              movedStart = newStart;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = find.byType(SingleChildScrollView).first;
    await tester.drag(scrollable, const Offset(0, 400));
    await tester.pumpAndSettle();

    final wednesdayTile = find.text('Gece Nöbeti').last;
    final tileCenter = tester.getCenter(wednesdayTile);
    final gesture = await tester.startGesture(tileCenter);
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.moveBy(const Offset(0, 2 * hourHeight));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(movedStart, DateTime(2026, 12, 9, 0, 0));
  });

  testWidgets('göreve kısa dokunma onTapOccurrence çağırır', (tester) async {
    await setWideScreen(tester);
    final task = occurrence(title: 'Biyoloji', start: wednesday.add(const Duration(hours: 9)));
    final api = FakeCalendarApi(occurrences: [task]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => clockNow,
    );
    await controller.start();

    Occurrence? tapped;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimeGrid(
            controller: controller,
            onTapOccurrence: (o) => tapped = o,
            onTapSlot: (_) {},
            onFirstDayChanged: (_) {},
            onMoveOccurrence: (_, _) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Biyoloji'));
    await tester.pumpAndSettle();

    expect(tapped?.taskId, task.taskId);
  });

  testWidgets('stampTemplate verilince önizleme gösterir ve boş yere tıklama onTapSlot çağırır', (
    tester,
  ) async {
    await setWideScreen(tester);
    final api = FakeCalendarApi();
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => clockNow,
    );
    await controller.start();

    DateTime? tappedSlot;
    const template = TaskTemplate(
      id: 'tpl-1',
      title: 'Çalışma Bloğu',
      durationMinutes: 90,
      calendarId: 'cal-ders',
      color: null,
      reminderMinutesBefore: 15,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimeGrid(
            controller: controller,
            onTapOccurrence: (_) {},
            onTapSlot: (slot) => tappedSlot = slot,
            onFirstDayChanged: (_) {},
            stampTemplate: template,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollOffset = tester
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView).first)
        .controller!
        .offset;
    const columnWidth = (1400 - 56) / 7;
    final wednesdayX = 56 + 2 * columnWidth + columnWidth / 2;
    final slot10Y = 60 + 10 * hourHeight - scrollOffset + 10;
    final targetPos = Offset(wednesdayX, slot10Y);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: targetPos);
    await tester.pump();
    await mouse.moveTo(targetPos + const Offset(1, 0));
    await tester.pump();

    expect(find.text('Çalışma Bloğu'), findsOneWidget);
    expect(find.text('10:00–11:30'), findsOneWidget);

    await tester.tapAt(targetPos);
    await tester.pumpAndSettle();

    expect(tappedSlot, DateTime(2026, 12, 9, 10, 0));
  });

  testWidgets('sürüklerken alt kenara gelince dikey kaydırma otomatik çalışır', (tester) async {
    await setWideScreen(tester);
    final task = occurrence(title: 'Sabah', start: wednesday.add(const Duration(hours: 9)));
    final api = FakeCalendarApi(occurrences: [task]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => clockNow,
    );
    await controller.start();

    DateTime? movedStart;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimeGrid(
            controller: controller,
            onTapOccurrence: (_) {},
            onTapSlot: (_) {},
            onFirstDayChanged: (_) {},
            onMoveOccurrence: (_, newStart) async {
              movedStart = newStart;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final vertical = tester
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView).first)
        .controller!;
    vertical.jumpTo(0);
    await tester.pump();

    final initialOffset = vertical.offset;
    final tileCenter = tester.getCenter(find.text('Sabah'));
    final gesture = await tester.startGesture(tileCenter);
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.moveTo(Offset(tileCenter.dx, 885));
    await tester.pump(const Duration(milliseconds: 200));

    expect(vertical.offset, greaterThan(initialOffset));

    await gesture.up();
    await tester.pumpAndSettle();

    expect(movedStart, isNotNull);
  });

  testWidgets(
    'kaynak sütun ağaçtan çıkınca hedef dışında bırakılan sürükleme otomatik kaydırmayı durdurur',
    (tester) async {
      await setWideScreen(tester);
      final task = occurrence(title: 'Sabah', start: wednesday.add(const Duration(hours: 9)));
      final api = FakeCalendarApi(occurrences: [task]);
      final controller = CalendarController(
        api: api,
        reminders: const NoopReminderService(),
        clock: () => clockNow,
      );
      addTearDown(controller.dispose);
      await controller.start();

      var moves = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TimeGrid(
              controller: controller,
              onTapOccurrence: (_) {},
              onTapSlot: (_) {},
              onFirstDayChanged: (_) {},
              onMoveOccurrence: (_, _) async => moves++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final horizontal = tester
          .widgetList<CustomScrollView>(find.byType(CustomScrollView))
          .last
          .controller!;
      final tileCenter = tester.getCenter(find.text('Sabah'));
      final gesture = await tester.startGesture(tileCenter);
      await tester.pump(const Duration(milliseconds: 250));
      await gesture.moveTo(const Offset(1395, 300));
      for (var i = 0; i < 400; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(find.text('Sabah', skipOffstage: false), findsOneWidget);

      await gesture.moveTo(const Offset(700, 30));
      await tester.pump(const Duration(milliseconds: 40));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 40));
      final offsetAfterDrop = horizontal.offset;
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();

      expect(horizontal.offset, closeTo(offsetAfterDrop, 200));
      final settled = horizontal.offset;
      await tester.pump(const Duration(seconds: 2));
      expect(horizontal.offset, settled);
      expect(moves, 0);
    },
  );

  testWidgets('yakınlaştır, uzaklaştır ve sıfırla saat yüksekliğini günceller', (tester) async {
    await setWideScreen(tester);
    final api = FakeCalendarApi();
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => clockNow,
    );
    await controller.start();

    final gridKey = GlobalKey<TimeGridState>();
    double? reportedHeight;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimeGrid(
            key: gridKey,
            controller: controller,
            onTapOccurrence: (_) {},
            onTapSlot: (_) {},
            onFirstDayChanged: (_) {},
            onMoveOccurrence: (_, _) async {},
            onZoomChanged: (h) => reportedHeight = h,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(gridKey.currentState!.currentHourHeight, hourHeight);

    gridKey.currentState!.zoomIn();
    await tester.pump();
    expect(gridKey.currentState!.currentHourHeight, greaterThan(hourHeight));
    expect(reportedHeight, closeTo(gridKey.currentState!.currentHourHeight / hourHeight, 0.001));

    final zoomedIn = gridKey.currentState!.currentHourHeight;
    gridKey.currentState!.zoomOut();
    await tester.pump();
    expect(gridKey.currentState!.currentHourHeight, lessThan(zoomedIn));

    gridKey.currentState!.zoomOut();
    await tester.pump();
    expect(gridKey.currentState!.currentHourHeight, lessThan(hourHeight));

    gridKey.currentState!.resetZoom();
    await tester.pump();
    expect(gridKey.currentState!.currentHourHeight, hourHeight);
  });

  testWidgets('iki parmakla kıstırma ve açma hareketi takvimde zoom yapar', (tester) async {
    await setWideScreen(tester);
    final api = FakeCalendarApi();
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => clockNow,
    );
    await controller.start();

    final gridKey = GlobalKey<TimeGridState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimeGrid(
            key: gridKey,
            controller: controller,
            onTapOccurrence: (_) {},
            onTapSlot: (_) {},
            onFirstDayChanged: (_) {},
            onMoveOccurrence: (_, _) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // İki parmakla dışa açma (zoom in)
    final p1 = await tester.startGesture(const Offset(400, 350), pointer: 1);
    final p2 = await tester.startGesture(const Offset(400, 450), pointer: 2);
    await tester.pump();
    await p1.moveTo(const Offset(400, 300));
    await p2.moveTo(const Offset(400, 500));
    await tester.pump();
    await p1.up();
    await p2.up();
    await tester.pumpAndSettle();

    final afterZoomIn = gridKey.currentState!.currentHourHeight;
    expect(afterZoomIn, greaterThan(hourHeight));

    // İki parmakla içe kıstırma (ters zoom / zoom out)
    final p3 = await tester.startGesture(const Offset(400, 300), pointer: 3);
    final p4 = await tester.startGesture(const Offset(400, 500), pointer: 4);
    await tester.pump();
    await p3.moveTo(const Offset(400, 380));
    await p4.moveTo(const Offset(400, 420));
    await tester.pump();
    await p3.up();
    await p4.up();
    await tester.pumpAndSettle();

    expect(gridKey.currentState!.currentHourHeight, lessThan(afterZoomIn));
    expect(gridKey.currentState!.visibleDays, greaterThan(1));
  });

  testWidgets('yakınlaştırma gün sayısını 1 güne indirir, uzaklaştırma Ay görünümüne geçer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final task = occurrence(title: 'Fizik', start: wednesday.add(const Duration(hours: 11)));
    final api = FakeCalendarApi(occurrences: [task]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => clockNow,
    );
    await controller.start();

    final gridKey = GlobalKey<TimeGridState>();
    Occurrence? tapped;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimeGrid(
            key: gridKey,
            controller: controller,
            onTapOccurrence: (o) => tapped = o,
            onTapSlot: (_) {},
            onFirstDayChanged: (_) {},
            onMoveOccurrence: (_, _) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Mobilde varsayılan 3 gün
    expect(gridKey.currentState!.visibleDays, 3);
    expect(gridKey.currentState!.isMonthMode, isFalse);

    // Yakınlaştırarak 1 güne kadar in
    for (var i = 0; i < 6; i++) {
      gridKey.currentState!.zoomIn();
    }
    await tester.pumpAndSettle();
    expect(gridKey.currentState!.visibleDays, 1);
    expect(gridKey.currentState!.zoomLabel, '1 gün');

    // Sıfırlayıp uzaklaştırarak 7 güne ve ardından Ay görünümüne geç
    gridKey.currentState!.resetZoom();
    await tester.pumpAndSettle();
    expect(gridKey.currentState!.visibleDays, 3);

    gridKey.currentState!.zoomOut();
    await tester.pumpAndSettle();
    expect(gridKey.currentState!.visibleDays, 5);

    gridKey.currentState!.zoomOut();
    await tester.pumpAndSettle();
    expect(gridKey.currentState!.visibleDays, 7);
    expect(gridKey.currentState!.isMonthMode, isFalse);

    // Bir adım daha uzaklaştırınca Ay görünümüne geçer
    gridKey.currentState!.zoomOut();
    await tester.pumpAndSettle();
    expect(gridKey.currentState!.isMonthMode, isTrue);
    expect(gridKey.currentState!.zoomLabel, 'Ay');
    expect(find.text('Pzt'), findsOneWidget);
    expect(find.text('Paz'), findsOneWidget);
    expect(find.text('Fizik'), findsOneWidget);

    // Ay görünümünde göreve dokununca onTapOccurrence tetiklenir
    await tester.tap(find.text('Fizik'));
    await tester.pumpAndSettle();
    expect(tapped?.title, 'Fizik');

    // Ay görünümünde iki parmakla açınca gün tablosuna geri döner
    final p1 = await tester.startGesture(const Offset(210, 380), pointer: 11);
    final p2 = await tester.startGesture(const Offset(210, 460), pointer: 12);
    await tester.pump();
    await p1.moveTo(const Offset(210, 300));
    await p2.moveTo(const Offset(210, 540));
    await tester.pump();
    await p1.up();
    await p2.up();
    await tester.pumpAndSettle();

    expect(gridKey.currentState!.isMonthMode, isFalse);
    expect(gridKey.currentState!.visibleDays, 7);
  });
}
