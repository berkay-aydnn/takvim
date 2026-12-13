import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takvim_app/app.dart';
import 'package:takvim_app/models/calendar_layer.dart';
import 'package:takvim_app/models/occurrence.dart';
import 'package:takvim_app/models/task.dart';
import 'package:takvim_app/screens/task_form_screen.dart';
import 'package:takvim_app/services/home_widget_service.dart';
import 'package:takvim_app/services/reminder_service.dart';
import 'package:takvim_app/state/calendar_controller.dart';

import 'fake_api.dart';

class _TaskCreatingFakeApi extends FakeCalendarApi {
  _TaskCreatingFakeApi({super.occurrences});

  final createdInputs = <TaskInput>[];
  int _nextTaskId = 100;

  @override
  Future<Task> createTask(TaskInput input) async {
    calls.add('createTask:${input.title}');
    createdInputs.add(input);
    final id = 'task-${_nextTaskId++}';
    final start = input.startAt.toLocal();
    final end = input.endAt.toLocal();
    occurrences = [
      ...occurrences,
      Occurrence(
        taskId: id,
        occurrenceDate:
            '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}',
        startAt: start,
        endAt: end,
        title: input.title,
        status: TaskStatus.todo,
        priority: 'medium',
        description: input.description,
        calendarId: input.calendarId,
        color: input.color,
        location: input.location,
        instructor: input.instructor,
        reminderMinutesBefore: input.reminderMinutesBefore,
        isRecurring: input.recurrence != null,
        isModified: false,
      ),
    ];
    return Task(
      id: id,
      title: input.title,
      description: input.description,
      startAt: input.startAt,
      endAt: input.endAt,
      timezone: input.timezone,
      status: TaskStatus.todo,
      priority: 'medium',
      calendarId: input.calendarId,
      color: input.color,
      location: input.location,
      instructor: input.instructor,
      reminderMinutesBefore: input.reminderMinutesBefore,
      recurrence: input.recurrence,
    );
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  group('buildWidgetPayload', () {
    test('bugün ve yarın görevlerini, detayları ve sayacı biçimlendirir', () {
      final now = DateTime(2026, 12, 9, 10, 0);
      final todayTask = Occurrence(
        taskId: 't1',
        occurrenceDate: '2026-12-09',
        startAt: DateTime(2026, 12, 9, 11, 0),
        endAt: DateTime(2026, 12, 9, 12, 30),
        title: 'Algoritmalar',
        status: TaskStatus.todo,
        priority: 'medium',
        description: null,
        calendarId: 'cal-ders',
        color: null,
        location: 'D-201',
        instructor: 'Prof. Kaya',
        reminderMinutesBefore: 15,
        isRecurring: false,
        isModified: false,
      );
      final tomorrowTask = occurrence(
        taskId: 't2',
        title: 'Koşu',
        start: DateTime(2026, 12, 10, 8, 0),
        calendarId: 'cal-kisisel',
      );
      final yesterdayTask = occurrence(
        taskId: 't0',
        title: 'Geçmiş',
        start: DateTime(2026, 12, 8, 9, 0),
      );

      final payload = buildWidgetPayload(
        upcoming: [tomorrowTask, yesterdayTask, todayTask],
        calendars: FakeCalendarApi.calendars,
        now: now,
      );

      expect(payload['countLabel'], 'Bugün 1 görev');
      final items = payload['items'] as List<Map<String, Object?>>;
      expect(items, hasLength(2));
      expect(items[0]['title'], 'Algoritmalar');
      expect(items[0]['timeLabel'], '11:00–12:30');
      expect(items[0]['subtitle'], 'D-201 · Prof. Kaya');
      expect(items[0]['colorHex'], '#5DCAA5');
      expect(items[1]['title'], 'Koşu');
      expect(items[1]['timeLabel'], 'Yarın · 08:00–09:00');
    });

    test('yaklaşan görev yoksa boş etiket döner', () {
      final payload = buildWidgetPayload(
        upcoming: const [],
        calendars: FakeCalendarApi.calendars,
        now: DateTime(2026, 12, 9, 10, 0),
      );
      expect(payload['countLabel'], 'Plan yok');
      expect(payload['items'], isEmpty);
    });
  });

  testWidgets('yeni plan oluştururken şablon olarak da kaydedilebilir', (tester) async {
    final api = _TaskCreatingFakeApi();
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => DateTime(2026, 12, 9, 10, 0),
    );
    addTearDown(controller.dispose);
    await controller.start();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr', 'TR'),
        supportedLocales: const [Locale('tr', 'TR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: TaskFormScreen(
          controller: controller,
          args: TaskFormArgs.create(DateTime(2026, 12, 9, 14, 0)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Başlık'), 'Lineer Cebir');
    final dersChip = find.text('Ders');
    await tester.ensureVisible(dersChip);
    await tester.pumpAndSettle();
    await tester.tap(dersChip);
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Yer'), 'Amfi 1');
    await tester.enterText(find.widgetWithText(TextField, 'Hoca'), 'Prof. Arslan');

    final saveAsTemplate = find.text('Şablon olarak da kaydet');
    await tester.scrollUntilVisible(saveAsTemplate, 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(saveAsTemplate);
    await tester.pumpAndSettle();

    final saveBtn = find.widgetWithText(FilledButton, 'Kaydet');
    await tester.scrollUntilVisible(saveBtn, 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(api.createdInputs, hasLength(1));
    expect(api.createdInputs.single.title, 'Lineer Cebir');
    expect(api.createdInputs.single.location, 'Amfi 1');
    expect(api.createdInputs.single.instructor, 'Prof. Arslan');

    expect(controller.templates, hasLength(1));
    expect(controller.templates.single.title, 'Lineer Cebir');
    expect(controller.templates.single.location, 'Amfi 1');
    expect(controller.templates.single.instructor, 'Prof. Arslan');
  });

  testWidgets('görev ayrıntısında Kopyala ile kopya formu açılır ve yeni görev oluşur', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final task = occurrence(
      taskId: 't1',
      title: 'Matematik',
      start: DateTime(2026, 12, 9, 9, 0),
    );
    final api = _TaskCreatingFakeApi(occurrences: [task]);
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => DateTime(2026, 12, 9, 10, 0),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(TakvimApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Matematik'));
    await tester.pumpAndSettle();

    expect(find.text('Kopyala'), findsOneWidget);
    await tester.tap(find.text('Kopyala'));
    await tester.pumpAndSettle();

    expect(find.text('Görevi kopyala'), findsOneWidget);
    final copySave = find.widgetWithText(FilledButton, 'Kaydet');
    await tester.scrollUntilVisible(copySave, 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(copySave);
    await tester.pumpAndSettle();

    expect(api.createdInputs, hasLength(1));
    expect(api.createdInputs.single.title, 'Matematik');
  });

  testWidgets('alt şablon seçilince damga modu alt şablon bilgilerini kullanır', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _TaskCreatingFakeApi();
    await api.createTemplate(
      const TaskTemplateInput(
        title: 'Ders',
        durationMinutes: 60,
        calendarId: 'cal-ders',
        subTemplates: [
          TaskSubTemplate(
            id: 'sub-fiz',
            title: 'Fizik I',
            durationMinutes: 90,
            location: 'B-102',
            instructor: 'Dr. Aydın',
          ),
        ],
      ),
    );
    final controller = CalendarController(
      api: api,
      reminders: const NoopReminderService(),
      clock: () => DateTime(2026, 12, 9, 10, 0),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(TakvimApp(controller: controller));
    await tester.pumpAndSettle();

    // Üst şablonu seçince alt şablon çubuğu açılır
    await tester.tap(find.text('Ders · 1 alt'));
    await tester.pumpAndSettle();

    expect(find.text('Alt şablon'), findsOneWidget);
    expect(find.text('Fizik I'), findsOneWidget);

    await tester.tap(find.text('Fizik I'));
    await tester.pumpAndSettle();

    expect(find.textContaining('"Fizik I" seçili'), findsOneWidget);
  });
}
