import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takvim_app/app.dart';
import 'package:takvim_app/models/calendar_layer.dart';
import 'package:takvim_app/services/api_exceptions.dart';
import 'package:takvim_app/services/reminder_service.dart';
import 'package:takvim_app/state/calendar_controller.dart';
import 'package:takvim_app/widgets/time_grid.dart';

import 'fake_api.dart';

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  testWidgets('haftalık tabloda görevler görünür, dokununca ayrıntı açılır', (tester) async {
    final api = FakeCalendarApi(
      occurrences: [
        occurrence(title: 'Matematik II', start: today.add(const Duration(hours: 9))),
        occurrence(
          taskId: 't2',
          title: 'Spor',
          start: today.add(const Duration(hours: 18)),
          isRecurring: true,
        ),
      ],
    );
    final controller = CalendarController(api: api, reminders: const NoopReminderService());

    await tester.pumpWidget(TakvimApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Matematik II'), findsOneWidget);
    expect(find.text('Spor'), findsOneWidget);
    await tester.ensureVisible(find.text('Spor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spor'));
    await tester.pumpAndSettle();
    expect(find.text('Tamamlandı'), findsOneWidget);

    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();
    expect(find.text('Sadece bu gün'), findsOneWidget);

    await tester.tap(find.text('Sadece bu gün'));
    await tester.pumpAndSettle();
    expect(api.calls, contains(startsWith('cancel:t2:')));
  });

  testWidgets('sunucu kapalıysa hata ve tekrar dene düğmesi görünür', (tester) async {
    final api = FakeCalendarApi(failWith: const NetworkException());
    final controller = CalendarController(api: api, reminders: const NoopReminderService());
    await tester.pumpWidget(TakvimApp(controller: controller));
    await tester.pumpAndSettle();
    expect(find.text(const NetworkException().message), findsOneWidget);
    expect(find.byType(TimeGrid, skipOffstage: false), findsOneWidget);

    api.failWith = null;
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();
    expect(find.text('Tekrar dene'), findsNothing);
    expect(find.text('Bugün'), findsOneWidget);
  });

  testWidgets('şablon düzenlenince seçili damga güncel şablonla devam eder', (tester) async {
    final api = FakeCalendarApi();
    await api.createTemplate(
      const TaskTemplateInput(title: 'Spor', durationMinutes: 60, calendarId: 'cal-kisisel'),
    );
    final controller = CalendarController(api: api, reminders: const NoopReminderService());
    await tester.pumpWidget(TakvimApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, 'Spor'));
    await tester.pumpAndSettle();
    expect(find.textContaining('"Spor" seçili'), findsOneWidget);

    await tester.tap(find.byTooltip('Şablonlarım'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spor'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Yüzme');
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.textContaining('"Yüzme" seçili'), findsOneWidget);
  });
}
