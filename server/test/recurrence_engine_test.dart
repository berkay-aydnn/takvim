import 'package:takvim_server/takvim_server.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import 'test_helpers.dart';

void main() {
  setUpAll(tzdata.initializeTimeZones);

  const engine = RecurrenceEngine();

  List<String> dates(List<Occurrence> list) =>
      list.map((o) => o.occurrenceDate.toString()).toList();

  List<Occurrence> expand(
    Task task,
    String from,
    String to, [
    List<RecurrenceException> exceptions = const [],
  ]) => engine.expand(task, exceptions, parseInstant(from)!, parseInstant(to)!);

  group('tekrarlamayan görev', () {
    final task = makeTask(startAt: '2026-12-01T06:00:00Z', endAt: '2026-12-01T07:30:00Z');

    test('aralığa değiyorsa tek gerçekleşme döner', () {
      final result = expand(task, '2026-11-30T21:00:00Z', '2026-12-01T21:00:00Z');
      expect(dates(result), ['2026-12-01']);
      expect(result.single.isModified, isFalse);
      expect(result.single.toJson()['isRecurring'], isFalse);
    });

    test('aralığın dışındaysa boş döner', () {
      expect(expand(task, '2026-12-02T00:00:00Z', '2026-12-03T00:00:00Z'), isEmpty);
    });

    test('bitişi tam aralık başına denk gelen görev dahil edilmez', () {
      expect(expand(task, '2026-12-01T07:30:00Z', '2026-12-02T00:00:00Z'), isEmpty);
    });

    test('gece yarısını aşan görev ertesi günün aralığında da görünür', () {
      final night = makeTask(startAt: '2026-12-01T19:00:00Z', endAt: '2026-12-02T03:00:00Z');
      expect(expand(night, '2026-12-01T21:00:00Z', '2026-12-02T21:00:00Z'), hasLength(1));
    });
  });

  group('günlük', () {
    test('iki günde bir', () {
      final task = makeTask(
        startAt: '2026-12-01T06:00:00Z',
        endAt: '2026-12-01T07:00:00Z',
        recurrence: rule(Frequency.daily, interval: 2),
      );
      final result = expand(task, '2026-11-30T21:00:00Z', '2026-12-07T21:00:00Z');
      expect(dates(result), ['2026-12-01', '2026-12-03', '2026-12-05', '2026-12-07']);
    });

    test('until günü dahildir', () {
      final task = makeTask(
        startAt: '2026-12-01T06:00:00Z',
        endAt: '2026-12-01T07:00:00Z',
        recurrence: rule(Frequency.daily, until: '2026-12-03'),
      );
      final result = expand(task, '2026-11-30T21:00:00Z', '2026-12-10T21:00:00Z');
      expect(dates(result), ['2026-12-01', '2026-12-02', '2026-12-03']);
    });
  });

  group('haftalık', () {
    test('seçili günlerde, ilk günden önceki günler atlanır', () {
      final task = makeTask(
        startAt: '2026-12-02T06:00:00Z',
        endAt: '2026-12-02T07:00:00Z',
        recurrence: rule(Frequency.weekly, byWeekday: ['MO', 'WE', 'FR']),
      );
      final result = expand(task, '2026-11-29T21:00:00Z', '2026-12-13T21:00:00Z');
      expect(dates(result), ['2026-12-02', '2026-12-04', '2026-12-07', '2026-12-09', '2026-12-11']);
    });

    test('byWeekday null ise başlangıç günü kullanılır, iki haftada bir', () {
      final task = makeTask(
        startAt: '2026-12-01T06:00:00Z',
        endAt: '2026-12-01T07:00:00Z',
        recurrence: rule(Frequency.weekly, interval: 2),
      );
      final result = expand(task, '2026-11-30T21:00:00Z', '2027-01-01T21:00:00Z');
      expect(dates(result), ['2026-12-01', '2026-12-15', '2026-12-29']);
    });
  });

  group('aylık', () {
    test('ayın 31i olmayan aylar atlanır', () {
      final task = makeTask(
        startAt: '2027-01-31T06:00:00Z',
        endAt: '2027-01-31T07:00:00Z',
        recurrence: rule(Frequency.monthly),
      );
      final first = expand(task, '2027-01-01T00:00:00Z', '2027-03-01T00:00:00Z');
      final second = expand(task, '2027-03-01T00:00:00Z', '2027-05-01T00:00:00Z');
      expect(dates(first), ['2027-01-31']);
      expect(dates(second), ['2027-03-31']);
    });
  });

  group('saat dilimi', () {
    test('yaz saati değişse de duvar saati korunur', () {
      final task = makeTask(
        timezone: 'Europe/Berlin',
        startAt: '2027-03-26T08:00:00Z',
        endAt: '2027-03-26T09:00:00Z',
        recurrence: rule(Frequency.daily),
      );
      final result = expand(task, '2027-03-26T00:00:00Z', '2027-03-30T00:00:00Z');
      expect(result.first.startAt, DateTime.utc(2027, 3, 26, 8));
      expect(result.last.startAt, DateTime.utc(2027, 3, 29, 7));
    });

    test('occurrenceDate görevin kendi saat dilimindeki gündür', () {
      final task = makeTask(
        startAt: '2026-12-01T22:30:00Z',
        endAt: '2026-12-01T23:00:00Z',
        recurrence: rule(Frequency.daily),
      );
      final result = expand(task, '2026-12-01T21:00:00Z', '2026-12-02T21:00:00Z');
      expect(dates(result), ['2026-12-02']);
    });
  });

  group('istisnalar', () {
    final task = makeTask(
      startAt: '2026-12-01T06:00:00Z',
      endAt: '2026-12-01T07:00:00Z',
      recurrence: rule(Frequency.daily),
    );

    test('iptal edilen gün görünmez, değiştirilen gün yeni değerlerle görünür', () {
      final exceptions = [
        RecurrenceException(
          id: 'e1',
          taskId: task.id,
          occurrenceDate: LocalDate(2026, 12, 2),
          type: ExceptionType.cancelled,
          overrides: null,
        ),
        RecurrenceException(
          id: 'e2',
          taskId: task.id,
          occurrenceDate: LocalDate(2026, 12, 3),
          type: ExceptionType.modified,
          overrides: OccurrenceOverrides(title: 'Telafi', status: TaskStatus.done),
        ),
      ];
      final result = expand(task, '2026-11-30T21:00:00Z', '2026-12-03T21:00:00Z', exceptions);
      expect(dates(result), ['2026-12-01', '2026-12-03']);
      expect(result.last.title, 'Telafi');
      expect(result.last.status, TaskStatus.done);
      expect(result.last.isModified, isTrue);
    });

    RecurrenceException moved(String date, String startAt, String endAt) => RecurrenceException(
      id: 'm-$date',
      taskId: task.id,
      occurrenceDate: LocalDate.tryParse(date)!,
      type: ExceptionType.modified,
      overrides: OccurrenceOverrides(startAt: parseInstant(startAt), endAt: parseInstant(endAt)),
    );

    test('ileri taşınan gün, asıl saati aralığın dışında kalsa da yeni aralıkta görünür', () {
      final exceptions = [moved('2026-12-02', '2026-12-10T08:00:00Z', '2026-12-10T09:00:00Z')];
      final result = expand(task, '2026-12-10T00:00:00Z', '2026-12-11T00:00:00Z', exceptions);
      expect(result.map((o) => (o.occurrenceDate.toString(), o.startAt)), [
        ('2026-12-02', DateTime.utc(2026, 12, 10, 8)),
        ('2026-12-10', DateTime.utc(2026, 12, 10, 6)),
      ]);
      expect(result.first.isModified, isTrue);
    });

    test('geri taşınan gün, asıl saati aralıktan sonra olsa da görünür', () {
      final exceptions = [moved('2026-12-20', '2026-12-03T08:00:00Z', '2026-12-03T09:00:00Z')];
      final result = expand(task, '2026-12-03T00:00:00Z', '2026-12-04T00:00:00Z', exceptions);
      expect(dates(result), ['2026-12-03', '2026-12-20']);
      expect(result.last.startAt, DateTime.utc(2026, 12, 3, 8));
    });

    test('başka güne taşınan gün asıl gününde görünmez', () {
      final exceptions = [moved('2026-12-02', '2026-12-10T08:00:00Z', '2026-12-10T09:00:00Z')];
      final result = expand(task, '2026-12-02T00:00:00Z', '2026-12-03T00:00:00Z', exceptions);
      expect(dates(result), isEmpty);
    });

    test('kurala uymayan güne ait eski istisna gösterilmez', () {
      final weekly = makeTask(
        startAt: '2026-12-01T06:00:00Z',
        endAt: '2026-12-01T07:00:00Z',
        recurrence: rule(Frequency.weekly),
      );
      final exceptions = [
        RecurrenceException(
          id: 'old',
          taskId: weekly.id,
          occurrenceDate: LocalDate(2026, 12, 2),
          type: ExceptionType.modified,
          overrides: OccurrenceOverrides(
            startAt: parseInstant('2026-12-10T08:00:00Z'),
            endAt: parseInstant('2026-12-10T09:00:00Z'),
          ),
        ),
      ];
      final result = expand(weekly, '2026-12-10T00:00:00Z', '2026-12-11T00:00:00Z', exceptions);
      expect(dates(result), isEmpty);
    });

    test('occursOn kurala uyan günleri tanır', () {
      expect(engine.occursOn(task, LocalDate(2026, 12, 5)), isTrue);
      expect(engine.occursOn(task, LocalDate(2026, 11, 30)), isFalse);
    });
  });
}
