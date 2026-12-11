import 'dart:convert';
import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:takvim_server/takvim_server.dart';

Future<void> main(List<String> args) async {
  if (args.length > 1 || args.contains('--help')) {
    final usage = args.length > 1 ? stderr : stdout;
    usage.writeln('Kullanım: dart run bin/export_snapshot.dart [dosya.json]');
    if (args.length > 1) exitCode = 64;
    return;
  }

  try {
    final pool = Pool<void>.withUrl(ServerConfig.fromEnvironment().databaseUrl);
    final Map<String, Object?> snapshot;
    try {
      snapshot = await PostgresTaskRepository(pool).exportSnapshot();
    } finally {
      await pool.close();
    }

    final json = '${const JsonEncoder.withIndent('  ').convert(snapshot)}\n';
    if (args.isEmpty) {
      stdout.write(json);
      await stdout.flush();
    } else {
      await File(args.single).writeAsString(json, flush: true);
    }
  } on FileSystemException catch (error) {
    stderr.writeln('Anlık görüntü yazılamadı. ${error.message}');
    exitCode = 1;
  } on Exception {
    stderr.writeln(
      'Anlık görüntü oluşturulamadı. DATABASE_URL ve veritabanı şemasını kontrol edin.',
    );
    exitCode = 1;
  }
}
