import 'dart:io';

class ServerConfig {
  const ServerConfig({required this.databaseUrl, required this.port, this.host = '127.0.0.1'});

  factory ServerConfig.fromEnvironment([Map<String, String>? env]) {
    final values = env ?? Platform.environment;
    return ServerConfig(
      databaseUrl:
          values['DATABASE_URL'] ??
          'postgresql://takvim:takvim@localhost:5432/calendar?sslmode=disable',
      host: values['HOST'] ?? '127.0.0.1',
      port: int.tryParse(values['PORT'] ?? '') ?? 8080,
    );
  }

  final String databaseUrl;
  final int port;
  final String host;
}
