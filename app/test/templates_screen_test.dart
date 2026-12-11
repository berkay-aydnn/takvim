import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:takvim_app/models/calendar_layer.dart';
import 'package:takvim_app/screens/templates_screen.dart';
import 'package:takvim_app/services/api_exceptions.dart';
import 'package:takvim_app/services/reminder_service.dart';
import 'package:takvim_app/state/calendar_controller.dart';

import 'fake_api.dart';

const _sport = TaskTemplateInput(
  title: 'Spor',
  durationMinutes: 60,
  calendarId: 'cal-kisisel',
  color: '#7F77DD',
  defaultStartTime: '18:30',
);

class _ReloadFailingApi extends FakeCalendarApi {
  bool failReload = false;

  @override
  Future<List<TaskTemplate>> fetchTemplates() async {
    if (failReload) throw const NetworkException();
    return super.fetchTemplates();
  }
}

Future<CalendarController> _open(WidgetTester tester, FakeCalendarApi api) async {
  final controller = CalendarController(api: api, reminders: const NoopReminderService());
  addTearDown(controller.dispose);
  await controller.start();
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: TemplatesScreen(controller: controller),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  testWidgets('şablon listesinde başlık, süre ve varsayılan saat görünür', (tester) async {
    final api = FakeCalendarApi();
    await api.createTemplate(_sport);
    await _open(tester, api);

    expect(find.text('Şablonlarım (1 / 10)'), findsOneWidget);
    expect(find.text('Spor'), findsOneWidget);
    expect(find.text('60 dk · 18:30'), findsOneWidget);
  });

  testWidgets('yeni şablon eklenince liste API üzerinden yenilenir', (tester) async {
    final api = FakeCalendarApi();
    final controller = await _open(tester, api);
    await tester.tap(find.byTooltip('Şablon ekle'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), '  Akşam yürüyüşü  ');
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(api.calls, contains('createTemplate'));
    expect(controller.templates.single.title, 'Akşam yürüyüşü');
    expect(find.text('Şablonlarım (1 / 10)'), findsOneWidget);
    expect(find.text('Akşam yürüyüşü'), findsOneWidget);
  });

  testWidgets('10 şablonda ekleme pasiftir ve API sınırı uygular', (tester) async {
    final api = FakeCalendarApi();
    for (var i = 0; i < TaskTemplate.limit; i++) {
      await api.createTemplate(_sport);
    }
    await _open(tester, api);

    expect(find.text('Şablonlarım (10 / 10)'), findsOneWidget);
    expect(find.text('En fazla 10 şablon'), findsOneWidget);
    final addButton = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Şablon ekle',
    );
    expect(tester.widget<IconButton>(addButton).onPressed, isNull);
    await expectLater(api.createTemplate(_sport), throwsA(isA<TemplateLimitException>()));
  });

  testWidgets('varsayılan saat temizlenir ve silme onay bekler', (tester) async {
    final api = FakeCalendarApi();
    final template = await api.createTemplate(_sport);
    final controller = await _open(tester, api);

    await tester.tap(find.text('Spor'));
    await tester.pumpAndSettle();
    final clearTime = find.byTooltip('Varsayılan saati kaldır');
    await tester.ensureVisible(clearTime);
    await tester.pumpAndSettle();
    await tester.tap(clearTime);
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(api.calls, contains('updateTemplate:${template.id}'));
    expect(controller.templates.single.defaultStartTime, isNull);
    expect(find.text('60 dk'), findsOneWidget);

    await tester.tap(find.byTooltip('Şablon seçenekleri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();
    expect(find.text('Şablonu sil'), findsOneWidget);
    expect(api.calls, isNot(contains('deleteTemplate:${template.id}')));

    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('deleteTemplate:${template.id}'));
    expect(find.text('Şablonlarım (0 / 10)'), findsOneWidget);
  });

  testWidgets('yenileme hatasında tekrar dene yalnızca listeyi yükler', (tester) async {
    final api = _ReloadFailingApi();
    final controller = await _open(tester, api);
    api.failReload = true;
    await tester.tap(find.byTooltip('Şablon ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Spor');
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Şablon listesi yenilenemedi.'), findsOneWidget);
    expect(controller.templates, isEmpty);
    expect(controller.error, isNull);

    api.failReload = false;
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();

    expect(controller.templates.single.title, 'Spor');
    expect(api.calls.where((call) => call == 'createTemplate'), hasLength(1));
  });
}
