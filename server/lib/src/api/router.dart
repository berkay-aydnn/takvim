import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'package:takvim_core/takvim_core.dart';
import 'json.dart';
import 'middleware.dart';

Handler buildHandler(TaskService service) {
  final router = Router(notFoundHandler: _notFound)
    ..get('/health', (Request _) => jsonResponse({'status': 'ok'}))
    ..get('/calendars', (Request _) async => jsonResponse(await service.calendars()))
    ..get('/templates', (Request _) async => jsonResponse(await service.templates()))
    ..post('/templates', (Request request) async {
      final template = await service.createTemplate(await readJsonObject(request));
      return jsonResponse(template, status: 201);
    })
    ..put('/templates/order', (Request request) async {
      final body = await readJsonObject(request);
      final ids = body['ids'];
      if (ids is! List || ids.any((id) => id is! String)) {
        throw TaskService.invalidTemplateOrder;
      }
      await service.reorderTemplates(ids.cast<String>());
      return Response(204);
    })
    ..patch('/templates/<id>', (Request request, String id) async {
      return jsonResponse(await service.updateTemplate(id, await readJsonObject(request)));
    })
    ..delete('/templates/<id>', (Request _, String id) async {
      await service.deleteTemplate(id);
      return Response(204);
    })
    ..get('/tasks', (Request _) async => jsonResponse(await service.tasks()))
    ..post('/tasks', (Request request) async {
      final task = await service.create(await readJsonObject(request));
      return jsonResponse(task, status: 201);
    })
    ..get('/tasks/<id>', (Request _, String id) async => jsonResponse(await service.task(id)))
    ..patch('/tasks/<id>', (Request request, String id) async {
      return jsonResponse(await service.update(id, await readJsonObject(request)));
    })
    ..delete('/tasks/<id>', (Request _, String id) async {
      await service.delete(id);
      return Response(204);
    })
    ..get('/tasks/<id>/exceptions', (Request _, String id) async {
      return jsonResponse(await service.exceptions(id));
    })
    ..post('/tasks/<id>/exceptions', (Request request, String id) async {
      final exception = await service.addException(id, await readJsonObject(request));
      return jsonResponse(exception, status: 201);
    })
    ..delete('/tasks/<id>/exceptions/<date>', (Request _, String id, String date) async {
      await service.removeException(id, date);
      return Response(204);
    })
    ..get('/occurrences', (Request request) async {
      final query = request.url.queryParameters;
      return jsonResponse(await service.occurrences(query['from'], query['to']));
    });

  return const Pipeline().addMiddleware(errorHandler()).addHandler(router.call);
}

Response _notFound(Request request) => jsonResponse(
  ApiException.notFound('${request.method} /${request.url.path} diye bir uç yok.').toJson(),
  status: 404,
);
