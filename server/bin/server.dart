import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:takvim_server/takvim_server.dart';
import 'package:timezone/data/latest.dart' as tzdata;

Future<void> main() async {
  tzdata.initializeTimeZones();
  final config = ServerConfig.fromEnvironment();

  final pool = Pool<void>.withUrl(config.databaseUrl);
  final repository = PostgresTaskRepository(pool);
  try {
    await repository.migrate();
  } catch (e) {
    stderr.writeln('Veritabanına bağlanılamadı: $e');
    stderr.writeln('DATABASE_URL: ${config.databaseUrl}');
    await pool.close();
    exit(1);
  }

  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addHandler(buildHandler(TaskService(repository)));

  final server = await io.serve(handler, InternetAddress.anyIPv4, config.port);
  stdout.writeln('Takvim API http://localhost:${server.port} adresinde çalışıyor.');

  ProcessSignal.sigint.watch().first.then((_) async {
    stdout.writeln('Kapatılıyor...');
    await server.close();
    await pool.close();
    exit(0);
  });
}
