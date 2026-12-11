import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:takvim_server/takvim_server.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const timezoneName = 'Europe/Istanbul';

Future<void> main(List<String> args) async {
  tzdata.initializeTimeZones();
  final config = ServerConfig.fromEnvironment();
  final pool = Pool<void>.withUrl(config.databaseUrl);
  final repository = PostgresTaskRepository(pool);
  final service = TaskService(repository);

  try {
    await repository.migrate();
    if (args.contains('--reset')) {
      await repository.deleteAllTasks();
      stdout.writeln('Tüm görevler silindi.');
    } else if ((await repository.listTasks()).isNotEmpty) {
      stdout.writeln(
        'Veritabanında zaten görev var. Silip yeniden doldurmak için: dart run bin/seed.dart --reset',
      );
      return;
    }
    await _seed(service);
    stdout.writeln('Örnek görevler eklendi.');
  } finally {
    await pool.close();
  }
}

Future<void> _seed(TaskService service) async {
  final location = tz.getLocation(timezoneName);
  final now = tz.TZDateTime.now(location);
  final today = LocalDate(now.year, now.month, now.day);

  String at(int offset, String hhmm) {
    final day = today.addDays(offset);
    final parts = hhmm.split(':').map(int.parse).toList();
    return formatInstant(tz.TZDateTime(location, day.year, day.month, day.day, parts[0], parts[1]));
  }

  String weekday(int offset) => today.addDays(offset).weekdayCode;
  final termEnd = today.addDays(60).toString();

  Future<String> task(int offset, String start, String end, Map<String, Object?> fields) async {
    final created = await service.create({
      'startAt': at(offset, start),
      'endAt': at(offset, end),
      'timezone': timezoneName,
      ...fields,
    });
    return created.id;
  }

  await task(-14, '09:00', '11:00', {
    'title': 'Matematik II',
    'calendarId': 'cal-ders',
    'location': 'B-204',
    'instructor': 'Doç. Dr. Yılmaz',
    'reminderMinutesBefore': 15,
    'recurrence': {
      'frequency': 'weekly',
      'interval': 1,
      'byWeekday': [weekday(0), weekday(2)],
      'until': termEnd,
    },
  });
  await task(-14, '13:00', '15:00', {
    'title': 'Fizik Lab',
    'calendarId': 'cal-ders',
    'location': 'Lab-3',
    'instructor': 'Dr. Kaya',
    'recurrence': {
      'frequency': 'weekly',
      'interval': 1,
      'byWeekday': [weekday(0)],
      'until': termEnd,
    },
  });
  await task(-14, '10:00', '12:00', {
    'title': 'İngilizce',
    'calendarId': 'cal-ders',
    'location': 'A-101',
    'recurrence': {
      'frequency': 'weekly',
      'interval': 1,
      'byWeekday': [weekday(1), weekday(3)],
      'until': termEnd,
    },
  });
  final sport = await task(-10, '18:30', '19:30', {
    'title': 'Spor',
    'calendarId': 'cal-kisisel',
    'reminderMinutesBefore': 30,
    'recurrence': {'frequency': 'daily', 'interval': 2},
  });
  final medicine = await task(-30, '21:00', '21:15', {
    'title': 'İlaç',
    'calendarId': 'cal-kisisel',
    'color': '#ED93B1',
    'reminderMinutesBefore': 0,
    'recurrence': {'frequency': 'daily', 'interval': 1},
  });
  await task(-28, '20:00', '20:30', {
    'title': 'Faturaları öde',
    'calendarId': 'cal-kisisel',
    'color': '#EF9F27',
    'reminderMinutesBefore': 60,
    'description': 'Elektrik, internet, telefon',
    'recurrence': {'frequency': 'monthly', 'interval': 1},
  });
  await task(0, '11:00', '12:00', {
    'title': 'Kütüphane çalışması',
    'calendarId': 'cal-kisisel',
    'reminderMinutesBefore': 30,
    'description': 'Fizik lab raporunu bitir, 3. bölüm grafikleri',
  });
  await task(0, '12:00', '13:00', {
    'title': 'Öğle arası',
    'calendarId': 'cal-kisisel',
    'color': '#FAC775',
  });
  await task(0, '14:00', '15:00', {
    'title': 'Proje toplantısı',
    'calendarId': 'cal-is',
    'priority': 'high',
    'reminderMinutesBefore': 10,
    'description': 'Sprint planı, online',
  });
  await task(1, '16:00', '17:30', {
    'title': 'Alışveriş',
    'calendarId': 'cal-kisisel',
    'color': '#ED93B1',
    'description': 'Süt, ekmek, kahve',
  });
  await task(5, '10:00', '12:00', {
    'title': 'Matematik vizesi',
    'calendarId': 'cal-ders',
    'location': 'Amfi-1',
    'priority': 'high',
    'reminderMinutesBefore': 1440,
    'color': '#E24B4A',
    'description': '1–5. bölümler, hesap makinesi serbest',
  });
  await service.create({
    'title': 'Gece vardiyası',
    'calendarId': 'cal-is',
    'location': 'Depo',
    'startAt': at(3, '22:00'),
    'endAt': at(4, '06:00'),
    'timezone': timezoneName,
  });

  await service.addException(sport, {
    'occurrenceDate': today.addDays(-2).toString(),
    'type': 'modified',
    'overrides': {'status': 'done'},
  });
  await service.addException(medicine, {
    'occurrenceDate': today.addDays(1).toString(),
    'type': 'cancelled',
  });
}
