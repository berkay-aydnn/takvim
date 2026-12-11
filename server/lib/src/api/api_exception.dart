class ApiException implements Exception {
  const ApiException(this.statusCode, this.code, this.message, [this.fields]);

  const ApiException.badRequest(String message) : this(400, 'bad_request', message);

  const ApiException.notFound([String message = 'Kayıt bulunamadı.'])
    : this(404, 'not_found', message);

  const ApiException.validation(
    Map<String, String> fields, [
    String message = 'Formda hatalı alanlar var.',
  ]) : this(400, 'validation_failed', message, fields);

  final int statusCode;
  final String code;
  final String message;
  final Map<String, String>? fields;

  Map<String, Object?> toJson() => {
    'error': {'code': code, 'message': message, if (fields != null) 'fields': fields},
  };

  @override
  String toString() => 'ApiException($statusCode, $code, $message, $fields)';
}
