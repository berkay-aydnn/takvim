class LocalDate implements Comparable<LocalDate> {
  LocalDate(int year, int month, int day) : _utc = DateTime.utc(year, month, day);

  LocalDate._(this._utc);

  factory LocalDate.fromDateTime(DateTime value) => LocalDate(value.year, value.month, value.day);

  static final _pattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  static LocalDate? tryParse(String text) {
    final match = _pattern.firstMatch(text);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final candidate = LocalDate(year, month, day);
    if (candidate.year != year || candidate.month != month || candidate.day != day) {
      return null;
    }
    return candidate;
  }

  final DateTime _utc;

  int get year => _utc.year;
  int get month => _utc.month;
  int get day => _utc.day;
  int get weekday => _utc.weekday;

  static const weekdayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

  String get weekdayCode => weekdayCodes[weekday - 1];

  LocalDate addDays(int days) => LocalDate._(DateTime.utc(year, month, day + days));

  LocalDate get startOfWeek => addDays(-(weekday - 1));

  int daysUntil(LocalDate other) => other._utc.difference(_utc).inDays;

  DateTime toUtcMidnight() => _utc;

  static int daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

  bool isBefore(LocalDate other) => compareTo(other) < 0;
  bool isAfter(LocalDate other) => compareTo(other) > 0;

  @override
  int compareTo(LocalDate other) => _utc.compareTo(other._utc);

  @override
  bool operator ==(Object other) => other is LocalDate && other._utc == _utc;

  @override
  int get hashCode => _utc.hashCode;

  @override
  String toString() {
    final y = year.toString().padLeft(4, '0');
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
