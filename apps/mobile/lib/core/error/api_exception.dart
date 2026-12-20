/// Un campo con error de validación (400 `errors[{path,message}]`).
class FieldError {
  const FieldError(this.path, this.message);

  final String path;
  final String message;
}

/// Error de la API (`application/problem+json`, RFC 9457) o de red.
///
/// El texto para el usuario sale de [code] (mapa propio), nunca del `detail` del servidor.
class ApiException implements Exception {
  const ApiException({
    required this.status,
    this.code,
    this.requestId,
    this.fieldErrors = const [],
    this.extensions = const {},
    this.isNetwork = false,
  });

  /// Sin respuesta del servidor (sin red, timeout, TLS).
  const ApiException.network()
    : status = 0,
      code = null,
      requestId = null,
      fieldErrors = const [],
      extensions = const {},
      isNetwork = true;

  final int status;
  final String? code;
  final String? requestId;
  final List<FieldError> fieldErrors;
  final Map<String, Object?> extensions;
  final bool isNetwork;

  bool get isUnauthorized => status == 401;
  bool get isPreconditionFailed => status == 412;
  bool get isConflict => status == 409;
  bool get isUnprocessable => status == 422;
  bool get isRateLimited => status == 429;
  bool get isServerError => status >= 500;

  /// Parsea un cuerpo `problem+json`. Tolera cuerpos inesperados.
  factory ApiException.fromProblem(int status, Object? body) {
    if (body is! Map) return ApiException(status: status);
    final errors = <FieldError>[];
    final raw = body['errors'];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map) {
          errors.add(FieldError('${e['path'] ?? ''}', '${e['message'] ?? ''}'));
        }
      }
    }
    const known = {
      'type',
      'title',
      'status',
      'detail',
      'code',
      'requestId',
      'errors',
      'instance',
    };
    return ApiException(
      status: status,
      code: body['code'] as String?,
      requestId: body['requestId'] as String?,
      fieldErrors: errors,
      extensions: {
        for (final e in body.entries)
          if (e.key is String && !known.contains(e.key))
            e.key as String: e.value,
      },
    );
  }

  @override
  String toString() =>
      'ApiException(status=$status, code=$code, requestId=$requestId)';
}

/// Normaliza un error capturado a [ApiException]. Los repositorios ya entregan [ApiException]
/// (ver `mapDioError`); cualquier otro error se trata como fallo de red.
ApiException asApiException(Object error) =>
    error is ApiException ? error : const ApiException.network();
