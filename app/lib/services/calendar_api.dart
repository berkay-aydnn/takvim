import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../models/task.dart';
import 'api_exceptions.dart';

abstract interface class CalendarApi {
  Future<List<CalendarLayer>> fetchCalendars();
  Future<List<TaskTemplate>> fetchTemplates();
  Future<TaskTemplate> createTemplate(TaskTemplateInput input);
  Future<TaskTemplate> updateTemplate(String id, Map<String, Object?> patch);
  Future<void> deleteTemplate(String id);
  Future<void> reorderTemplates(List<String> ids);
  Future<List<Occurrence>> fetchOccurrences(DateTime from, DateTime to);
  Future<Task> fetchTask(String id);
  Future<Task> createTask(TaskInput input);
  Future<Task> updateTask(String id, Map<String, Object?> patch);
  Future<void> deleteTask(String id);
  Future<void> cancelOccurrence(String taskId, String occurrenceDate);
  Future<void> modifyOccurrence(
    String taskId,
    String occurrenceDate,
    Map<String, Object?> overrides,
  );
}

class HttpCalendarApi implements CalendarApi {
  HttpCalendarApi(this.baseUrl, {http.Client? client}) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  @override
  Future<List<CalendarLayer>> fetchCalendars() async {
    final list = await _send('GET', '/calendars') as List;
    return list.map((e) => CalendarLayer.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<List<TaskTemplate>> fetchTemplates() async {
    final list = await _send('GET', '/templates') as List;
    return list.map((e) => TaskTemplate.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<TaskTemplate> createTemplate(TaskTemplateInput input) async => TaskTemplate.fromJson(
    await _send('POST', '/templates', input.toJson()) as Map<String, dynamic>,
  );

  @override
  Future<TaskTemplate> updateTemplate(String id, Map<String, Object?> patch) async =>
      TaskTemplate.fromJson(
        await _send('PATCH', '/templates/${Uri.encodeComponent(id)}', patch)
            as Map<String, dynamic>,
      );

  @override
  Future<void> deleteTemplate(String id) =>
      _send('DELETE', '/templates/${Uri.encodeComponent(id)}');

  @override
  Future<void> reorderTemplates(List<String> ids) =>
      _send('PUT', '/templates/order', {'ids': ids});

  @override
  Future<List<Occurrence>> fetchOccurrences(DateTime from, DateTime to) async {
    final query = Uri(
      queryParameters: {'from': from.toUtc().toIso8601String(), 'to': to.toUtc().toIso8601String()},
    ).query;
    final list = await _send('GET', '/occurrences?$query') as List;
    return list.map((e) => Occurrence.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<Task> fetchTask(String id) async =>
      Task.fromJson(await _send('GET', '/tasks/$id') as Map<String, dynamic>);

  @override
  Future<Task> createTask(TaskInput input) async =>
      Task.fromJson(await _send('POST', '/tasks', input.toJson()) as Map<String, dynamic>);

  @override
  Future<Task> updateTask(String id, Map<String, Object?> patch) async =>
      Task.fromJson(await _send('PATCH', '/tasks/$id', patch) as Map<String, dynamic>);

  @override
  Future<void> deleteTask(String id) => _send('DELETE', '/tasks/$id');

  @override
  Future<void> cancelOccurrence(String taskId, String occurrenceDate) => _send(
    'POST',
    '/tasks/$taskId/exceptions',
    {'occurrenceDate': occurrenceDate, 'type': 'cancelled'},
  );

  @override
  Future<void> modifyOccurrence(
    String taskId,
    String occurrenceDate,
    Map<String, Object?> overrides,
  ) => _send('POST', '/tasks/$taskId/exceptions', {
    'occurrenceDate': occurrenceDate,
    'type': 'modified',
    'overrides': overrides,
  });

  Future<Object?> _send(String method, String path, [Object? body]) async {
    final request = http.Request(method, Uri.parse('$baseUrl$path'));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 10)),
      );
    } catch (_) {
      throw const NetworkException();
    }

    if (response.statusCode == 204) return null;
    final text = utf8.decode(response.bodyBytes);
    final decoded = text.isEmpty ? null : jsonDecode(text);
    if (response.statusCode >= 200 && response.statusCode < 300) return decoded;

    final error = decoded is Map<String, dynamic>
        ? decoded['error'] as Map<String, dynamic>?
        : null;
    final message = error?['message'] as String? ?? 'Sunucu hatası (${response.statusCode}).';
    if (response.statusCode == 400 && error?['code'] == 'validation_failed') {
      final fields = (error?['fields'] as Map<String, dynamic>? ?? {}).cast<String, String>();
      throw ValidationException(message, fields);
    }
    if (response.statusCode == 404) throw NotFoundException(message);
    if (response.statusCode == 409 && error?['code'] == 'template_limit') {
      throw const TemplateLimitException();
    }
    throw ApiException(message);
  }
}
