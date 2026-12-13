import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:takvim_server/takvim_server.dart';
import 'package:test/test.dart';

void main() {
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

  const draft = {'title': '  Yürüyüş  ', 'durationMinutes': 60, 'calendarId': 'cal-kisisel'};

  test('POST /templates 201 döner, GET şablonları sırayla listeler', () async {
    final (status, body) = await call('POST', '/templates', {
      ...draft,
      'defaultStartTime': '18:30',
    });
    expect(status, 201);
    final id = (body as Map)['id'];
    expect(id, startsWith('tpl-'));
    expect(body, {
      ...draft,
      'id': id,
      'title': 'Yürüyüş',
      'color': null,
      'description': null,
      'location': null,
      'instructor': null,
      'reminderMinutesBefore': null,
      'defaultStartTime': '18:30',
      'subTemplates': <Object?>[],
    });

    await call('POST', '/templates', {...draft, 'title': 'Bisiklet'});
    final (listStatus, list) = await call('GET', '/templates');
    expect(listStatus, 200);
    expect((list as List).map((template) => (template as Map)['title']), [
      ...defaultTemplates.map((template) => template.title),
      'Yürüyüş',
      'Bisiklet',
    ]);
  });

  test('PUT /templates/order geçerli sıralamayı kaydeder, geçersiz listeyi reddeder', () async {
    final ids = defaultTemplates.map((template) => template.id).toList().reversed.toList();
    expect(await call('PUT', '/templates/order', {'ids': ids}), (204, null));

    for (final invalid in [
      ids.skip(1).toList(),
      [ids.first, ...ids.skip(2), ids.first],
      [5],
    ]) {
      final (status, body) = await call('PUT', '/templates/order', {'ids': invalid});
      expect(status, 400);
      final error = (body as Map)['error'] as Map;
      expect(error['code'], 'validation_failed');
      expect(error['fields'], contains('ids'));
    }

    final (_, list) = await call('GET', '/templates');
    expect((list as List).map((template) => (template as Map)['id']), ids);
  });

  test('POST /templates eşzamanlı isteklerde 11. kayıt için 409 döner', () async {
    final (_, before) = await call('GET', '/templates');
    final available = 10 - (before as List).length;
    final results = await Future.wait([
      for (var i = 0; i <= available; i++) call('POST', '/templates', draft),
    ]);
    expect(results.where((result) => result.$1 == 201), hasLength(available));
    expect(results.singleWhere((result) => result.$1 == 409).$2, {
      'error': {'code': 'template_limit', 'message': 'En fazla 10 şablon oluşturabilirsin.'},
    });
    final (_, after) = await call('GET', '/templates');
    expect(after, hasLength(10));
    final ids = (after as List).map((template) => (template as Map)['id']);
    expect(ids.toSet(), hasLength(10));
  });

  test('POST /templates geçersiz alanlar için 400 ve fields döner', () async {
    final (status, body) = await call('POST', '/templates', {
      'title': ' ',
      'durationMinutes': 4,
      'calendarId': 'cal-yok',
      'color': '#123',
      'reminderMinutesBefore': -1,
      'defaultStartTime': '24:00',
    });
    expect(status, 400);
    final error = (body as Map)['error'] as Map;
    expect(error['code'], 'validation_failed');
    expect(
      (error['fields'] as Map).keys,
      unorderedEquals([
        'title',
        'durationMinutes',
        'calendarId',
        'color',
        'reminderMinutesBefore',
        'defaultStartTime',
      ]),
    );
  });

  test('PATCH /templates/:id nullable alanları ayarlar ve temizler', () async {
    final (_, created) = await call('POST', '/templates', draft);
    final path = '/templates/${(created as Map)['id']}';
    const values = {'defaultStartTime': '00:00', 'color': '#7F77DD', 'reminderMinutesBefore': 0};

    final (status, updated) = await call('PATCH', path, values);
    expect(status, 200);
    expect(updated, {...created, ...values});

    final (invalidStatus, _) = await call('PATCH', path, {'defaultStartTime': '9:00'});
    expect(invalidStatus, 400);

    final clearedFields = {for (final key in values.keys) key: null};
    final (clearStatus, cleared) = await call('PATCH', path, clearedFields);
    expect(clearStatus, 200);
    expect(cleared, {...created, ...clearedFields});
  });

  test('DELETE /templates/:id 204, silinen şablon için DELETE ve PATCH 404 döner', () async {
    final (_, created) = await call('POST', '/templates', draft);
    final path = '/templates/${(created as Map)['id']}';

    final (deleteStatus, deleted) = await call('DELETE', path);
    expect(deleteStatus, 204);
    expect(deleted, isNull);
    final (repeatStatus, _) = await call('DELETE', path);
    expect(repeatStatus, 404);
    final (patchStatus, _) = await call('PATCH', path, {'title': 'Güncel'});
    expect(patchStatus, 404);

    final (_, list) = await call('GET', '/templates');
    expect(
      (list as List).map((template) => (template as Map)['id']),
      isNot(contains(created['id'])),
    );
  });
}
