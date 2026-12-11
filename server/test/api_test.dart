import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:takvim_server/takvim_server.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  setUpAll(tzdata.initializeTimeZones);

  late Handler handler;

  setUp(() {
    handler = buildHandler(TaskService(MemoryTaskRepository()));
  });

  Future<(int, Object?)> call(String method, String path, [Object? body]) async {
    final response = await handler(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        body: body == null ? null : jsonEncode(body),
      ),
    );
    final text = await response.readAsString();
    return (response.statusCode, text.isEmpty ? null : jsonDecode(text));
  }

  Map<String, Object?> weekly() => {
    'title': 'Matematik',
    'startAt': '2026-12-01T06:00:00Z',
    'endAt': '2026-12-01T08:00:00Z',
    'timezone': 'Europe/Istanbul',
    'calendarId': 'cal-ders',
    'recurrence': {
      'frequency': 'weekly',
      'byWeekday': ['TU', 'TH'],
    },
  };

  test('GET /health', () async {
    final (status, body) = await call('GET', '/health');
    expect(status, 200);
    expect(body, {'status': 'ok'});
  });

  test('POST /tasks 201 döner ve sunucu alanlarını üretir', () async {
    final (status, body) = await call('POST', '/tasks', weekly());
    expect(status, 201);
    final task = body as Map<String, Object?>;
    expect(task['id'], isA<String>());
    expect(task['status'], 'todo');
    expect(task['createdAt'], endsWith('Z'));
  });

  test('POST /tasks doğrulama hatası 400 ve fields döner', () async {
    final (status, body) = await call('POST', '/tasks', {...weekly(), 'title': ''});
    expect(status, 400);
    final error = (body as Map)['error'] as Map;
    expect(error['code'], 'validation_failed');
    expect((error['fields'] as Map).keys, contains('title'));
  });

  test('PATCH sadece gönderilen alanları değiştirir, null alanı temizler', () async {
    final (_, created) = await call('POST', '/tasks', {...weekly(), 'location': 'B-204'});
    final id = (created as Map)['id'];
    final (status, body) = await call('PATCH', '/tasks/$id', {'status': 'done', 'location': null});
    expect(status, 200);
    final task = body as Map;
    expect(task['status'], 'done');
    expect(task['location'], isNull);
    expect(task['title'], 'Matematik');
  });

  test('GET /occurrences tekrarları açar, istisnaları uygular', () async {
    final (_, created) = await call('POST', '/tasks', weekly());
    final id = (created as Map)['id'];

    final (cancelStatus, _) = await call('POST', '/tasks/$id/exceptions', {
      'occurrenceDate': '2026-12-03',
      'type': 'cancelled',
    });
    expect(cancelStatus, 201);

    final (wrongStatus, _) = await call('POST', '/tasks/$id/exceptions', {
      'occurrenceDate': '2026-12-02',
      'type': 'cancelled',
    });
    expect(wrongStatus, 400);

    final (status, body) = await call(
      'GET',
      '/occurrences?from=2026-11-30T21:00:00Z&to=2026-12-07T21:00:00Z',
    );
    expect(status, 200);
    final days = (body as List).map((o) => (o as Map)['occurrenceDate']).toList();
    expect(days, ['2026-12-01']);

    final (deleteStatus, _) = await call('DELETE', '/tasks/$id/exceptions/2026-12-03');
    expect(deleteStatus, 204);
    final (_, after) = await call(
      'GET',
      '/occurrences?from=2026-11-30T21:00:00Z&to=2026-12-07T21:00:00Z',
    );
    expect(after, hasLength(2));
  });

  test('GET /occurrences parametre hataları 400 döner', () async {
    final (missing, _) = await call('GET', '/occurrences');
    final (tooLong, _) = await call(
      'GET',
      '/occurrences?from=2026-01-01T00:00:00Z&to=2026-06-01T00:00:00Z',
    );
    expect(missing, 400);
    expect(tooLong, 400);
  });

  test('DELETE /tasks/:id 204, sonra 404', () async {
    final (_, created) = await call('POST', '/tasks', weekly());
    final id = (created as Map)['id'];
    final (first, _) = await call('DELETE', '/tasks/$id');
    final (second, _) = await call('DELETE', '/tasks/$id');
    final (get, _) = await call('GET', '/tasks/$id');
    expect([first, second, get], [204, 404, 404]);
  });

  test('bozuk JSON 400 bad_request döner', () async {
    final response = await handler(
      Request('POST', Uri.parse('http://localhost/tasks'), body: '{bozuk'),
    );
    expect(response.statusCode, 400);
  });

  test('bilinmeyen uç 404 JSON döner', () async {
    final (status, body) = await call('GET', '/yok');
    expect(status, 404);
    expect(((body as Map)['error'] as Map)['code'], 'not_found');
  });
}
