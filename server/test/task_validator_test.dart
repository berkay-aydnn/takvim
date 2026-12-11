import 'package:takvim_server/takvim_server.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  setUpAll(tzdata.initializeTimeZones);

  final validator = TaskValidator(calendarIds: {'cal-ders'});

  Map<String, Object?> valid() => {
    'title': 'Ders',
    'startAt': '2026-12-01T06:00:00Z',
    'endAt': '2026-12-01T07:00:00Z',
    'timezone': 'Europe/Istanbul',
    'calendarId': 'cal-ders',
  };

  Map<String, String> errorsOf(Map<String, Object?> json) {
    try {
      validator.parseDraft(json);
      return {};
    } on ApiException catch (e) {
      return e.fields ?? {};
    }
  }

  test('geçerli görev varsayılanlarla ayrıştırılır', () {
    final draft = validator.parseDraft(valid());
    expect(draft.status, TaskStatus.todo);
    expect(draft.priority, TaskPriority.medium);
    expect(draft.recurrence, isNull);
  });

  test('boş başlık ve ters zaman reddedilir', () {
    final errors = errorsOf({...valid(), 'title': '  ', 'endAt': '2026-12-01T05:00:00Z'});
    expect(errors.keys, containsAll(['title', 'endAt']));
  });

  test('saat dilimi belirtilmeyen zaman reddedilir', () {
    expect(errorsOf({...valid(), 'startAt': '2026-12-01T06:00:00'}), contains('startAt'));
  });

  test('bilinmeyen takvim, renk ve saat dilimi reddedilir', () {
    final errors = errorsOf({
      ...valid(),
      'calendarId': 'yok',
      'color': 'kırmızı',
      'timezone': 'Mars/Olympus',
    });
    expect(errors.keys, containsAll(['calendarId', 'color', 'timezone']));
  });

  test('haftalık tekrarda boş gün listesi reddedilir', () {
    final errors = errorsOf({
      ...valid(),
      'recurrence': {'frequency': 'weekly', 'byWeekday': <String>[]},
    });
    expect(errors, contains('recurrence'));
  });

  test('until ilk günden önce olamaz', () {
    final errors = errorsOf({
      ...valid(),
      'recurrence': {'frequency': 'daily', 'until': '2026-11-30'},
    });
    expect(errors, contains('until'));
  });

  test('hafta günleri pazartesiden başlayarak sıralanır', () {
    final draft = validator.parseDraft({
      ...valid(),
      'recurrence': {
        'frequency': 'weekly',
        'byWeekday': ['FR', 'MO'],
      },
    });
    expect(draft.recurrence!.byWeekday, ['MO', 'FR']);
    expect(draft.recurrence!.interval, 1);
  });
}
