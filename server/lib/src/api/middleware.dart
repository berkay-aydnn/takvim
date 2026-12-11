import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

import 'package:takvim_core/takvim_core.dart';
import 'json.dart';

Middleware errorHandler() {
  return (Handler inner) {
    return (Request request) async {
      try {
        return await inner(request);
      } on ApiException catch (e) {
        return jsonResponse(e.toJson(), status: e.statusCode);
      } on FormatException {
        const error = ApiException.badRequest('İstek gövdesi geçerli bir JSON değil.');
        return jsonResponse(error.toJson(), status: error.statusCode);
      } catch (e, stack) {
        stderr.writeln(
          '[${DateTime.now().toIso8601String()}] ${request.method} ${request.url}: $e',
        );
        stderr.writeln(stack);
        return jsonResponse(
          const ApiException(
            500,
            'internal_error',
            'Sunucuda beklenmeyen bir hata oluştu.',
          ).toJson(),
          status: 500,
        );
      }
    };
  };
}

Future<Map<String, Object?>> readJsonObject(Request request) async {
  final text = await request.readAsString(utf8);
  final decoded = text.trim().isEmpty ? null : jsonDecode(text);
  if (decoded is! Map<String, Object?>) {
    throw const ApiException.badRequest('İstek gövdesi bir JSON nesnesi olmalı.');
  }
  return decoded;
}
