import 'package:intl/intl.dart';

const locale = 'tr_TR';

DateTime startOfDay(DateTime date) => DateTime(date.year, date.month, date.day);

DateTime addDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days, date.hour, date.minute);

DateTime startOfWeek(DateTime date) => addDays(startOfDay(date), -(date.weekday - 1));

bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String dateKey(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

DateTime parseDateKey(String key) => DateFormat('yyyy-MM-dd').parseStrict(key);

String weekdayCodeOf(DateTime date) =>
    const ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'][date.weekday - 1];

String formatTime(DateTime date) => DateFormat.Hm(locale).format(date);

String formatDayTitle(DateTime date) => DateFormat('d MMMM EEEE', locale).format(date);

String formatLongDate(DateTime date) => DateFormat('d MMMM y', locale).format(date);

String formatMonthTitle(DateTime date) => DateFormat('MMMM y', locale).format(date);

String formatMonthShort(DateTime date) => DateFormat.MMM(locale).format(date);

String formatWeekdayShort(DateTime date) => DateFormat.E(locale).format(date);

String formatDuration(Duration duration) {
  final total = duration.inMinutes < 0 ? 0 : duration.inMinutes;
  final days = total ~/ 1440;
  final hours = (total % 1440) ~/ 60;
  final minutes = total % 60;
  if (days > 0) return hours > 0 ? '$days gün $hours sa' : '$days gün';
  if (hours > 0) return minutes > 0 ? '$hours sa $minutes dk' : '$hours sa';
  return '$minutes dk';
}

String reminderLabel(int minutes) =>
    minutes == 0 ? 'Tam vaktinde' : '${formatDuration(Duration(minutes: minutes))} önce';
