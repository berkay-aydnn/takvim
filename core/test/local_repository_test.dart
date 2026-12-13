import 'dart:convert';
import 'dart:io';

import 'package:takvim_core/takvim_core.dart';
import 'package:test/test.dart';

const taskBody = {
  'title': 'Ders',
  'calendarId': 'cal-ders',
  'startAt': '2026-12-01T09:00:00.123456Z',
  'endAt': '2026-12-01T10:00:00.123456Z',
  'timezone': 'Europe/Istanbul',
  'recurrence': {'frequency': 'daily', 'interval': 1, 'until': '2026-12-04'},
};

const templateBody = {'title': 'Açılış', 'calendarId': 'cal-is', 'durationMinutes': 30};

Future<List<Map<String, Object?>>> occurrences(TaskService service) async =>
    (await service.occurrences(
      '2026-12-01T00:00:00Z',
      '2026-12-05T00:00:00Z',
    )).map((occurrence) => occurrence.toJson()).toList();

void main() {
  setUpAll(initializeTakvimTimeZones);

  test('snapshot tekrarları, istisnaları, kimlikleri ve şablon sırasını korur', () async {
    final source = MemoryTaskRepository();
    final service = TaskService(source);
    final task = await service.create(taskBody);
    await service.addException(task.id, {'occurrenceDate': '2026-12-02', 'type': 'cancelled'});
    await service.addException(task.id, {
      'occurrenceDate': '2026-12-03',
      'type': 'modified',
      'overrides': {'status': 'done', 'title': 'Değişen ders'},
    });
    final order = defaultTemplates.reversed.map((template) => template.id).toList();
    await service.reorderTemplates(order);

    final destination = MemoryTaskRepository();
    final exportedAt = DateTime.utc(2026, 12, 11);
    final snapshot = exportSnapshot(source, exportedAt: exportedAt);
    importSnapshot(destination, jsonEncode(snapshot));

    expect(exportSnapshot(destination, exportedAt: exportedAt), snapshot);
    expect((await destination.findTask(task.id))!.startAt, task.startAt);
    expect(await occurrences(TaskService(destination)), await occurrences(service));
    expect((await occurrences(service)).map((item) => item['title']), [
      'Ders',
      'Değişen ders',
      'Ders',
    ]);
  });

  test('geçersiz JSON, sürüm ve geçersiz kayıt depoyu değiştirmez', () async {
    final repository = MemoryTaskRepository();
    await TaskService(repository).create(taskBody);
    final exportedAt = DateTime.utc(2026, 12, 11);
    final before = exportSnapshot(repository, exportedAt: exportedAt);
    final invalid = [
      '{',
      {...before, 'format': 'bilinmeyen'},
      {...before, 'version': 2},
      {
        ...before,
        'exceptions': [
          {'id': 'bozuk'},
        ],
      },
      {...before, 'calendars': <Object?>[], 'templates': <Object?>[], 'tasks': <Object?>[]},
      {
        ...before,
        'templates': [
          for (var i = 0; i < 11; i++)
            {'id': 'tpl-$i', 'title': 'Şablon $i', 'calendarId': 'cal-ders', 'durationMinutes': 30},
        ],
      },
      {
        ...before,
        'tasks': [
          {...(before['tasks'] as List).single as Map<String, Object?>, 'recurrence': null},
        ],
        'exceptions': [
          {
            'id': '11111111-1111-4111-a111-111111111111',
            'taskId': ((before['tasks'] as List).single as Map<String, Object?>)['id'],
            'occurrenceDate': '2026-12-02',
            'type': 'cancelled',
          },
        ],
      },
      '${' ' * (maxSnapshotBytes + 1)}{}',
    ];
    for (final json in invalid) {
      expect(() => importSnapshot(repository, json), throwsA(isA<SnapshotFormatException>()));
      expect(exportSnapshot(repository, exportedAt: exportedAt), before);
    }
  });

  test('yeni şablon sona eklenir ve sıralama tam permütasyon gerektirir', () async {
    final service = TaskService(MemoryTaskRepository());
    final template = await service.createTemplate(templateBody);
    final initial = [...defaultTemplates.map((template) => template.id), template.id];
    expect((await service.templates()).map((template) => template.id), initial);
    final order = initial.reversed.toList();
    await service.reorderTemplates(order);
    for (final ids in [
      order.skip(1).toList(),
      [order[1], ...order.skip(1)],
    ]) {
      await expectLater(
        service.reorderTemplates(ids),
        throwsA(
          isA<ApiException>()
              .having((error) => error.statusCode, 'statusCode', 400)
              .having((error) => error.code, 'code', 'validation_failed')
              .having((error) => error.fields, 'fields', contains('ids')),
        ),
      );
    }
    expect((await service.templates()).map((template) => template.id), order);
  });

  group('FileTaskRepository', () {
    late Directory directory;
    late File file;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('takvim-test-');
      file = File('${directory.path}/takvim.json');
    });

    tearDown(() => directory.delete(recursive: true));

    test('eşzamanlı yazmaları kaydeder ve yeniden açar', () async {
      final repository = await FileTaskRepository.open(file);
      final service = TaskService(repository);
      expect(await service.calendars(), defaultCalendars);
      expect(await service.templates(), defaultTemplates);
      final tasks = await Future.wait([
        service.create(taskBody),
        service.create({...taskBody, 'title': 'İkinci ders'}),
      ]);
      final reopened = await FileTaskRepository.open(file);
      expect(
        (await reopened.listTasks()).map((task) => task.id),
        unorderedEquals(tasks.map((task) => task.id)),
      );
      expect(await File('${file.path}.bak').exists(), isTrue);
    });

    test('içe aktarma diske kaydolur ve geçersiz içe aktarma dosyayı korur', () async {
      final source = MemoryTaskRepository();
      final task = await TaskService(source).create(taskBody);
      final repository = await FileTaskRepository.open(file);

      await repository.importSnapshot(exportSnapshot(source));
      expect((await (await FileTaskRepository.open(file)).listTasks()).single.id, task.id);

      final before = await file.readAsBytes();
      await expectLater(
        repository.importSnapshot('{"format":"takvim-snapshot","version":2}'),
        throwsA(isA<SnapshotFormatException>()),
      );
      expect(await file.readAsBytes(), before);
      expect((await repository.listTasks()).single.id, task.id);
    });

    test('bozuk ana dosya için önceki sürümü açar ve yedeği korur', () async {
      final service = TaskService(await FileTaskRepository.open(file));
      final first = await service.create(taskBody);
      await service.create({...taskBody, 'title': 'İkinci ders'});
      final backup = File('${file.path}.bak');
      final previous = await backup.readAsString();
      await file.writeAsString('{');
      final recovered = await FileTaskRepository.open(file);
      expect((await recovered.listTasks()).single.id, first.id);
      await TaskService(recovered).createTemplate(templateBody);
      expect(await backup.readAsString(), previous);
      expect(
        (await FileTaskRepository.open(file)).exportSnapshot()['tasks'],
        recovered.exportSnapshot()['tasks'],
      );
    });

    test('bozuk ana dosya ve geçersiz yedek sürümü açık hata verir', () async {
      await file.writeAsString('{');
      await File('${file.path}.bak').writeAsString('{"format":"takvim-snapshot","version":2}');
      await expectLater(
        FileTaskRepository.open(file),
        throwsA(
          isA<SnapshotFormatException>().having(
            (error) => error.message,
            'message',
            allOf(contains('yedeği'), contains('sürüm')),
          ),
        ),
      );
    });

    test('başarısız yazma belleği değiştirmez ve kuyruk sonraki yazmayı işler', () async {
      final repository = await FileTaskRepository.open(file);
      final service = TaskService(repository);
      final conflictingDirectory = await Directory(file.path).create();
      await expectLater(service.create(taskBody), throwsA(isA<FileSystemException>()));
      expect(await service.tasks(), isEmpty);
      await conflictingDirectory.delete();
      await service.create(taskBody);
      expect((await (await FileTaskRepository.open(file)).listTasks()), hasLength(1));
    });
  });

  test('şablon alt şablonları ve hoca/yer alanları snapshot ile korunur ve eski snapshot uyumludur', () async {
    final source = MemoryTaskRepository();
    final service = TaskService(source);
    final created = await service.createTemplate({
      'title': 'Ders',
      'calendarId': 'cal-ders',
      'durationMinutes': 90,
      'description': 'Haftalık ders',
      'location': 'D-101',
      'instructor': 'Prof. Dr. Kaya',
      'subTemplates': [
        {
          'id': 'sub-mat',
          'title': 'Matematik I',
          'durationMinutes': 120,
          'defaultStartTime': '09:00',
          'location': 'Amfi 2',
          'instructor': 'Doç. Dr. Yılmaz',
          'description': 'Analiz',
        },
      ],
    });

    final exportedAt = DateTime.utc(2026, 12, 11);
    final snapshot = exportSnapshot(source, exportedAt: exportedAt);

    final destination = MemoryTaskRepository();
    importSnapshot(destination, jsonEncode(snapshot));
    final imported = (await destination.listTemplates()).firstWhere((t) => t.id == created.id);
    expect(imported.location, 'D-101');
    expect(imported.instructor, 'Prof. Dr. Kaya');
    expect(imported.description, 'Haftalık ders');
    expect(imported.subTemplates, hasLength(1));
    expect(imported.subTemplates.single.title, 'Matematik I');
    expect(imported.subTemplates.single.location, 'Amfi 2');
    expect(imported.subTemplates.single.instructor, 'Doç. Dr. Yılmaz');

    // Eski sürüm snapshot (yeni opsiyonel alanlar olmadan) sorunsuz yüklenmeli
    final legacyTemplates = (snapshot['templates'] as List)
        .map((item) {
          final map = Map<String, Object?>.from(item as Map);
          map
            ..remove('description')
            ..remove('location')
            ..remove('instructor')
            ..remove('subTemplates');
          return map;
        })
        .toList();
    final legacyDestination = MemoryTaskRepository();
    importSnapshot(legacyDestination, jsonEncode({...snapshot, 'templates': legacyTemplates}));
    final legacyImported = (await legacyDestination.listTemplates()).firstWhere((t) => t.id == created.id);
    expect(legacyImported.location, isNull);
    expect(legacyImported.instructor, isNull);
    expect(legacyImported.subTemplates, isEmpty);
  });
}
