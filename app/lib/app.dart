import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'state/calendar_controller.dart';
import 'state/theme_controller.dart';

class TakvimApp extends StatelessWidget {
  TakvimApp({super.key, required this.controller, ThemeController? theme})
    : theme = theme ?? ThemeController();

  final CalendarController controller;
  final ThemeController theme;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: theme,
      builder: (context, _) => MaterialApp(
        title: 'Takvim',
        debugShowCheckedModeBanner: false,
        locale: const Locale('tr', 'TR'),
        supportedLocales: const [Locale('tr', 'TR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        themeMode: theme.mode,
        theme: theme.lightTheme,
        darkTheme: theme.darkTheme,
        home: HomeScreen(controller: controller, theme: theme),
      ),
    );
  }
}
