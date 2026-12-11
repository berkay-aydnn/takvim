import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppTheme {
  system('Sistem', Icons.brightness_auto),
  light('Açık', Icons.light_mode),
  dim('Koyu gri', Icons.contrast),
  dark('Koyu', Icons.dark_mode);

  const AppTheme(this.label, this.icon);

  final String label;
  final IconData icon;
}

const _seed = Color(0xFF7F77DD);
const _prefsKey = 'theme';

class ThemeController extends ChangeNotifier {
  ThemeController({AppTheme initial = AppTheme.dim}) : _theme = initial;

  AppTheme _theme;
  AppTheme get theme => _theme;

  static Future<ThemeController> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      final theme = AppTheme.values.where((t) => t.name == saved).firstOrNull;
      return ThemeController(initial: theme ?? AppTheme.dim);
    } catch (e) {
      debugPrint('Tema okunamadı: $e');
      return ThemeController();
    }
  }

  Future<void> select(AppTheme theme) async {
    if (theme == _theme) return;
    _theme = theme;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, theme.name);
    } catch (e) {
      debugPrint('Tema kaydedilemedi: $e');
    }
  }

  ThemeMode get mode => switch (_theme) {
    AppTheme.system => ThemeMode.system,
    AppTheme.light => ThemeMode.light,
    AppTheme.dim || AppTheme.dark => ThemeMode.dark,
  };

  ThemeData get lightTheme => ThemeData(colorSchemeSeed: _seed, useMaterial3: true);

  ThemeData get darkTheme => _theme == AppTheme.dark ? _darkTheme : _dimTheme;
}

final _darkTheme = ThemeData(
  colorSchemeSeed: _seed,
  brightness: Brightness.dark,
  useMaterial3: true,
);

final _dimTheme = () {
  final base = ColorScheme.fromSeed(seedColor: _seed, brightness: Brightness.dark);
  final scheme = base.copyWith(
    surface: const Color(0xFF2B2C33),
    surfaceContainerLowest: const Color(0xFF26272D),
    surfaceContainerLow: const Color(0xFF303139),
    surfaceContainer: const Color(0xFF35363E),
    surfaceContainerHigh: const Color(0xFF3B3C45),
    surfaceContainerHighest: const Color(0xFF43444D),
    outlineVariant: const Color(0xFF4E4F5A),
  );
  return ThemeData(colorScheme: scheme, useMaterial3: true);
}();
