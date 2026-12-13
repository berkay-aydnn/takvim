import 'dart:async';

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

const _reading = TaskTemplateInput(title: 'Okuma', durationMinutes: 30, calendarId: 'cal-kisisel');

const _coding = TaskTemplateInput(title: 'Kodlama', durationMinutes: 90, calendarId: 'cal-ders');

class _ReloadFailingApi extends FakeCalendarApi {
  bool failReload = false;

  @override
  Future<List<TaskTemplate>> fetchTemplates() async {
    if (failReload) throw const NetworkException();
    return super.fetchTemplates();
  }
}

class _SlowReorderApi extends FakeCalendarApi {
  final reorderGate = Completer<void>();

  @override
  Future<void> reorderTemplates(List<String> ids) async {
    await reorderGate.future;
    return super.reorderTemplates(ids);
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

Future<void> _dragHandle(WidgetTester tester, int fromIndex, double dy) async {
  final handle = find.byIcon(Icons.drag_handle).at(fromIndex);
  final gesture = await tester.startGesture(tester.getCenter(handle));
  await tester.pump();
  const steps = 6;
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(0, dy / steps));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pump();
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

  testWidgets('sürükleyince şablon sırası API üzerinden güncellenir', (tester) async {
    final api = FakeCalendarApi();
    await api.createTemplate(_sport);
    await api.createTemplate(_reading);
    await api.createTemplate(_coding);
    final controller = await _open(tester, api);

    expect(find.text('Sırayı değiştirmek için tutamaktan sürükle'), findsOneWidget);
    final handles = find.byIcon(Icons.drag_handle);
    final dy = tester.getCenter(handles.at(2)).dy - tester.getCenter(handles.at(0)).dy + 20;
    await _dragHandle(tester, 0, dy);
    await tester.pumpAndSettle();

    expect(api.calls, contains('reorderTemplates:tpl-2,tpl-3,tpl-1'));
    expect(controller.templates.map((t) => t.id).toList(), ['tpl-2', 'tpl-3', 'tpl-1']);
    expect(
      tester.getTopLeft(find.text('Okuma')).dy,
      lessThan(tester.getTopLeft(find.text('Kodlama')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Kodlama')).dy,
      lessThan(tester.getTopLeft(find.text('Spor')).dy),
    );
  });

  testWidgets('sıralama hatasında eski sıraya dönülür ve SnackBar gösterilir', (tester) async {
    final api = FakeCalendarApi();
    await api.createTemplate(_sport);
    await api.createTemplate(_reading);
    await api.createTemplate(_coding);
    final controller = await _open(tester, api);
    api.failWith = const NetworkException();

    final handles = find.byIcon(Icons.drag_handle);
    final dy = tester.getCenter(handles.at(2)).dy - tester.getCenter(handles.at(0)).dy + 20;
    await _dragHandle(tester, 0, dy);
    await tester.pumpAndSettle();

    expect(api.calls, contains('reorderTemplates:tpl-2,tpl-3,tpl-1'));
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text(const NetworkException().message), findsOneWidget);
    expect(controller.templates.map((t) => t.id).toList(), ['tpl-1', 'tpl-2', 'tpl-3']);
    expect(
      tester.getTopLeft(find.text('Spor')).dy,
      lessThan(tester.getTopLeft(find.text('Okuma')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Okuma')).dy,
      lessThan(tester.getTopLeft(find.text('Kodlama')).dy),
    );
  });

  testWidgets('sıralama sürerken iyimser sıra görünür ve ikinci sıralama engellenir', (
    tester,
  ) async {
    final api = _SlowReorderApi();
    await api.createTemplate(_sport);
    await api.createTemplate(_reading);
    final controller = await _open(tester, api);

    final handles = find.byIcon(Icons.drag_handle);
    final dy = tester.getCenter(handles.at(1)).dy - tester.getCenter(handles.at(0)).dy + 20;
    await _dragHandle(tester, 0, dy);
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      tester.getTopLeft(find.text('Okuma')).dy,
      lessThan(tester.getTopLeft(find.text('Spor')).dy),
    );
    expect(controller.templates.map((t) => t.id).toList(), ['tpl-1', 'tpl-2']);

    await _dragHandle(tester, 0, dy);
    await tester.pump(const Duration(milliseconds: 300));

    api.reorderGate.complete();
    await tester.pumpAndSettle();

    expect(api.calls.where((call) => call.startsWith('reorderTemplates:')).toList(), [
      'reorderTemplates:tpl-2,tpl-1',
    ]);
    expect(controller.templates.map((t) => t.id).toList(), ['tpl-2', 'tpl-1']);
  });

  testWidgets('şablon kopyalanabilir ve alt şablon eklenebilir', (tester) async {
    final api = FakeCalendarApi();
    await api.createTemplate(_coding);
    final controller = await _open(tester, api);

    // Alt şablon ekle
    await tester.tap(find.byTooltip('Şablon seçenekleri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alt şablon ekle'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), 'Veri Yapıları');
    await tester.enterText(find.widgetWithText(TextField, 'Yer (isteğe bağlı)'), 'Lab-3');
    await tester.enterText(find.widgetWithText(TextField, 'Hoca (isteğe bağlı)'), 'Dr. Demir');
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(controller.templates.single.subTemplates, hasLength(1));
    expect(controller.templates.single.subTemplates.single.title, 'Veri Yapıları');
    expect(controller.templates.single.subTemplates.single.location, 'Lab-3');
    expect(controller.templates.single.subTemplates.single.instructor, 'Dr. Demir');
    expect(find.text('Veri Yapıları · Lab-3 · Dr. Demir'), findsOneWidget);

    // Şablonu kopyala
    await tester.tap(find.byTooltip('Şablon seçenekleri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kopyala'));
    await tester.pumpAndSettle();
    expect(find.text('Şablonu kopyala'), findsOneWidget);
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(controller.templates, hasLength(2));
    expect(controller.templates.last.title, 'Kodlama (kopya)');
    expect(controller.templates.last.subTemplates, hasLength(1));
  });
}
