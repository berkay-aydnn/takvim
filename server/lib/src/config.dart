import 'dart:io';

class ServerConfig {
  const ServerConfig({required this.databaseUrl, required this.port});

  factory ServerConfig.fromEnvironment([Map<String, String>? env]) {
    final values = env ?? Platform.environment;
    return ServerConfig(
      databaseUrl:
          values['DATABASE_URL'] ??
          'postgresql://takvim:takvim@localhost:5432/calendar?sslmode=disable',
      port: int.tryParse(values['PORT'] ?? '') ?? 8080,
    );
  }

  final String databaseUrl;
  final int port;
}
