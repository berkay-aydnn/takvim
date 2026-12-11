import 'package:material_ui/material_ui.dart';

const fallbackColor = Color(0xFF888780);

const palette = [
  '#7F77DD',
  '#5DCAA5',
  '#F0997B',
  '#FAC775',
  '#ED93B1',
  '#85B7EB',
  '#97C459',
  '#E24B4A',
];

Color parseHexColor(String? hex) {
  if (hex == null || hex.length != 7) return fallbackColor;
  final value = int.tryParse(hex.substring(1), radix: 16);
  return value == null ? fallbackColor : Color(0xFF000000 | value);
}

Color readableOn(Color background) =>
    background.computeLuminance() > 0.45 ? const Color(0xFF1F1F1F) : Colors.white;
