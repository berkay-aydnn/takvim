import '../models/task.dart';
import 'dates.dart';

const _weekdayShort = {
  'MO': 'Pzt',
  'TU': 'Sal',
  'WE': 'Çar',
  'TH': 'Per',
  'FR': 'Cum',
  'SA': 'Cmt',
  'SU': 'Paz',
};

String weekdayShortName(String code) => _weekdayShort[code]!;

String describeRecurrence(Recurrence rule, DateTime firstStart) {
  final every = rule.interval == 1;
  var text = switch (rule.frequency) {
    Frequency.daily => every ? 'Her gün' : '${rule.interval} günde bir',
    Frequency.weekly => [
      every ? 'Her hafta' : '${rule.interval} haftada bir',
      if (rule.byWeekday != null && rule.byWeekday!.isNotEmpty)
        rule.byWeekday!.map(weekdayShortName).join(', '),
    ].join(' '),
    Frequency.monthly =>
      '${every ? 'Her ay' : '${rule.interval} ayda bir'}, ayın ${firstStart.day}. günü',
  };
  if (rule.until != null) text += ' · bitiş ${formatLongDate(parseDateKey(rule.until!))}';
  return text;
}
