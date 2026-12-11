import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'config.dart';
import 'services/calendar_api.dart';
import 'services/reminder_service.dart';
import 'state/calendar_controller.dart';
import 'state/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR');
  final reminders = LocalReminderService();
  await reminders.init();
  final controller = CalendarController(api: HttpCalendarApi(apiUrl), reminders: reminders);
  final theme = await ThemeController.load();
  runApp(TakvimApp(controller: controller, theme: theme));
}
