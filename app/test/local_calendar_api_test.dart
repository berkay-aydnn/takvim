import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:takvim_app/models/calendar_layer.dart';
import 'package:takvim_app/models/occurrence.dart';
import 'package:takvim_app/models/task.dart';
import 'package:takvim_app/services/api_exceptions.dart';
import 'package:takvim_app/services/local_calendar_api.dart';
import 'package:takvim_core/takvim_core.dart' as core;

void main() {
  late Directory directory;
  late File file;
  late LocalCalendarApi api;
  final from = DateTime.utc(2026, 12, 11);
  final to = DateTime.utc(2026, 12, 15);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('takvim-app-test-');
    addTearDown(() => directory.delete(recursive: true));
    file = File('${directory.path}/takvim.json');
    api = LocalCalendarApi(await core.FileTaskRepository.open(file));
  });

  test('loads the default calendars and templates', () async {
    expect(
      (await api.fetchCalendars()).map((calendar) => calendar.name),
      unorderedEquals(['Ders', 'Kişisel', 'İş']),
    );
    expect((await api.fetchTemplates()).map((template) => template.title), [
      'Spor',
      'Ders çalış',
      'Alışveriş',
      'Toplantı',
    ]);
  });

  test('a created task appears in occurrences and survives reopening', () async {
    final input = _taskInput();
    final task = await api.createTask(input);
    expect(task.startAt, input.startAt);
    expect(task.startAt.isUtc, isTrue);

    final occurrence = (await api.fetchOccurrences(from, to)).single;
    expect(occurrence.taskId, task.id);
    expect(occurrence.startAt, input.startAt.toLocal());
    expect(occurrence.startAt.isUtc, isFalse);

    final reopened = LocalCalendarApi(await core.FileTaskRepository.open(file));
    expect((await reopened.fetchTask(task.id)).title, task.title);
    expect((await reopened.fetchOccurrences(from, to)).map(_occurrenceValues), [
      _occurrenceValues(occurrence),
    ]);
  });

  test('maps validation errors and preserves field messages', () async {
    await expectLater(
      api.createTask(_taskInput(title: '')),
      throwsA(
        isA<ValidationException>().having((error) => error.fields, 'fields', contains('title')),
      ),
    );
  });

  test('maps the eleventh template to TemplateLimitException', () async {
    final templates = await api.fetchTemplates();
    for (var index = templates.length; index < TaskTemplate.limit; index++) {
      await api.createTemplate(_templateInput(index));
    }
    await expectLater(
      api.createTemplate(_templateInput(TaskTemplate.limit)),
      throwsA(isA<TemplateLimitException>()),
    );
    expect(await api.fetchTemplates(), hasLength(TaskTemplate.limit));
  });

  test('persists the requested template order', () async {
    final templates = await api.fetchTemplates();
    final ids = templates.reversed.map((template) => template.id).toList();
    await api.reorderTemplates(ids);
    expect((await api.fetchTemplates()).map((template) => template.id), ids);

    final reopened = LocalCalendarApi(await core.FileTaskRepository.open(file));
    expect((await reopened.fetchTemplates()).map((template) => template.id), ids);
  });

  test('imports exported occurrences and exceptions into another file', () async {
    final task = await api.createTask(
      _taskInput(recurrence: const Recurrence(frequency: Frequency.daily)),
    );
    await api.cancelOccurrence(task.id, '2026-12-12');
    await api.modifyOccurrence(task.id, '2026-12-13', {'title': 'Değişen görev'});
    final expected = await api.fetchOccurrences(from, to);
    expect(expected.map((occurrence) => occurrence.occurrenceDate), [
      '2026-12-11',
      '2026-12-13',
      '2026-12-14',
    ]);
    expect(expected[1].title, 'Değişen görev');

    final targetFile = File('${directory.path}/imported.json');
    final target = LocalCalendarApi(await core.FileTaskRepository.open(targetFile));
    await target.createTask(_taskInput(title: 'Değiştirilecek görev'));
    await target.importSnapshot(jsonEncode(api.exportSnapshot()));
    final reopened = LocalCalendarApi(await core.FileTaskRepository.open(targetFile));
    expect(
      (await reopened.fetchOccurrences(from, to)).map(_occurrenceValues),
      expected.map(_occurrenceValues),
    );
  });

  test('a malformed import preserves the current plan and file', () async {
    final task = await api.createTask(_taskInput());
    final previousFile = await file.readAsString();

    await expectLater(api.importSnapshot('{'), throwsA(isA<core.SnapshotFormatException>()));

    expect(await file.readAsString(), previousFile);
    expect((await api.fetchOccurrences(from, to)).single.taskId, task.id);
  });
}

TaskInput _taskInput({String title = 'Yerel görev', Recurrence? recurrence}) => TaskInput(
  title: title,
  description: null,
  startAt: DateTime.utc(2026, 12, 11, 9),
  endAt: DateTime.utc(2026, 12, 11, 10),
  timezone: 'Europe/Istanbul',
  calendarId: 'cal-kisisel',
  color: null,
  location: null,
  instructor: null,
  reminderMinutesBefore: null,
  recurrence: recurrence,
);

TaskTemplateInput _templateInput(int index) =>
    TaskTemplateInput(title: 'Şablon $index', durationMinutes: 30, calendarId: 'cal-kisisel');

List<Object?> _occurrenceValues(Occurrence occurrence) => [
  occurrence.key,
  occurrence.startAt,
  occurrence.endAt,
  occurrence.title,
  occurrence.isModified,
];
