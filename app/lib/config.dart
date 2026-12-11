import 'dart:io';

const _apiUrlOverride = String.fromEnvironment('API_URL');

String get apiUrl {
  if (_apiUrlOverride.isNotEmpty) return _apiUrlOverride;
  return Platform.isAndroid ? 'http://10.0.2.2:8080' : 'http://localhost:8080';
}

const reminderLookahead = Duration(days: 7);
