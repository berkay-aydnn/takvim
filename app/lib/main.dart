import 'dart:io';

import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:takvim_core/takvim_core.dart' as core;

import 'app.dart';
import 'services/home_widget_service.dart';
import 'services/local_calendar_api.dart';
import 'services/reminder_service.dart';
import 'state/calendar_controller.dart';
import 'state/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR');
  core.initializeTakvimTimeZones();
  final core.FileTaskRepository repository;
  File? file;
  try {
    final directory = await getApplicationSupportDirectory();
    file = File('${directory.path}${Platform.pathSeparator}takvim.json');
    repository = await core.FileTaskRepository.open(file);
  } catch (error) {
    final message = error is core.SnapshotFormatException
        ? error.message
        : 'Takvim verisine erişilemiyor. Veri dizinini ve dosya izinlerini kontrol et.';
    final path = file?.path ?? (error is FileSystemException ? error.path : null);
    runApp(_DataErrorApp(message: message, path: path));
    return;
  }
  final reminders = LocalReminderService();
  await reminders.init();
  final controller = CalendarController(
    api: LocalCalendarApi(repository),
    reminders: reminders,
    homeWidget: AndroidHomeWidgetService(),
  );
  final theme = await ThemeController.load();
  runApp(TakvimApp(controller: controller, theme: theme));
}

class _DataErrorApp extends StatelessWidget {
  const _DataErrorApp({required this.message, required this.path});

  final String message;
  final String? path;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Takvim',
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      appBar: AppBar(title: const Text('Takvim verisi açılamadı')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(message),
          const SizedBox(height: 12),
          SelectableText(path ?? 'Veri dizini bulunamadı (takvim.json).'),
        ],
      ),
    ),
  );
}
