class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ValidationException extends ApiException {
  const ValidationException(super.message, this.fields);

  final Map<String, String> fields;
}

class NotFoundException extends ApiException {
  const NotFoundException([super.message = 'Kayıt bulunamadı.']);
}

class TemplateLimitException extends ApiException {
  const TemplateLimitException() : super('En fazla 10 şablon oluşturabilirsin.');
}

class NetworkException extends ApiException {
  const NetworkException([super.message = 'Sunucuya ulaşılamadı. Backend çalışıyor mu?']);
}
