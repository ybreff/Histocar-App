enum Flavor { dev, staging, prod }

/// Error de configuración (variable de entorno inválida). Se lanza al arrancar, no en la primera
/// llamada a la API.
class ConfigException implements Exception {
  const ConfigException(this.message);

  final String message;

  @override
  String toString() => 'ConfigException: $message';
}

/// Configuración por entorno.
///
/// Todo lo que puede cambiar sin tocar código se lee de variables de compilación (`--dart-define`,
/// o varias a la vez con `--dart-define-from-file=env/<flavor>.json`). Sin secretos en el repo.
/// Cada variable es opcional: si falta, se usa el valor por defecto del flavor (la URL) o de la app.
///
/// | Variable                         | Por defecto      | Qué controla                                  |
/// |----------------------------------|------------------|-----------------------------------------------|
/// | `API_BASE_URL`                   | según flavor     | URL base de la API, con prefijo `/api/v1`     |
/// | `API_CONNECT_TIMEOUT_SECONDS`    | 15               | Timeout de conexión a la API                  |
/// | `API_RECEIVE_TIMEOUT_SECONDS`    | 30               | Timeout de respuesta de la API                |
/// | `API_SEND_TIMEOUT_SECONDS`       | 30               | Timeout de envío a la API                     |
/// | `UPLOAD_CONNECT_TIMEOUT_SECONDS` | 20               | Conexión al almacenamiento (subida de fotos)  |
/// | `UPLOAD_SEND_TIMEOUT_SECONDS`    | 180              | Envío de un archivo al almacenamiento         |
/// | `UPLOAD_RECEIVE_TIMEOUT_SECONDS` | 30               | Respuesta del almacenamiento                  |
/// | `NOTIFICATIONS_POLL_SECONDS`     | 60               | Cada cuánto se consulta la insignia de avisos |
/// | `IMAGE_MAX_SIDE_PX`              | 2560             | Lado máximo de las fotos al capturarlas       |
/// | `IMAGE_JPEG_QUALITY`             | 80               | Calidad JPEG (1–100) de las fotos             |
///
/// La URL debe incluir el prefijo `/api/v1`. En prod apunta al dominio de Firebase Hosting o a un
/// dominio propio de la API (ver Plan/01 B2): el acceso directo a `*.run.app` se cerrará.
class AppConfig {
  const AppConfig({
    required this.flavor,
    required this.apiBaseUrl,
    this.apiConnectTimeout = const Duration(seconds: 15),
    this.apiReceiveTimeout = const Duration(seconds: 30),
    this.apiSendTimeout = const Duration(seconds: 30),
    this.uploadConnectTimeout = const Duration(seconds: 20),
    this.uploadSendTimeout = const Duration(minutes: 3),
    this.uploadReceiveTimeout = const Duration(seconds: 30),
    this.notificationsPollInterval = const Duration(seconds: 60),
    this.imageMaxSidePx = 2560,
    this.imageJpegQuality = 80,
  });

  final Flavor flavor;
  final String apiBaseUrl;
  final Duration apiConnectTimeout;
  final Duration apiReceiveTimeout;
  final Duration apiSendTimeout;
  final Duration uploadConnectTimeout;
  final Duration uploadSendTimeout;
  final Duration uploadReceiveTimeout;
  final Duration notificationsPollInterval;
  final int imageMaxSidePx;
  final int imageJpegQuality;

  bool get isProd => flavor == Flavor.prod;

  /// Valores inyectados en compilación. `String.fromEnvironment` solo funciona con literales
  /// constantes, por eso se listan una por una; vacío = "no definida".
  static const _compileTimeEnv = <String, String>{
    'API_BASE_URL': String.fromEnvironment('API_BASE_URL'),
    'API_CONNECT_TIMEOUT_SECONDS': String.fromEnvironment(
      'API_CONNECT_TIMEOUT_SECONDS',
    ),
    'API_RECEIVE_TIMEOUT_SECONDS': String.fromEnvironment(
      'API_RECEIVE_TIMEOUT_SECONDS',
    ),
    'API_SEND_TIMEOUT_SECONDS': String.fromEnvironment(
      'API_SEND_TIMEOUT_SECONDS',
    ),
    'UPLOAD_CONNECT_TIMEOUT_SECONDS': String.fromEnvironment(
      'UPLOAD_CONNECT_TIMEOUT_SECONDS',
    ),
    'UPLOAD_SEND_TIMEOUT_SECONDS': String.fromEnvironment(
      'UPLOAD_SEND_TIMEOUT_SECONDS',
    ),
    'UPLOAD_RECEIVE_TIMEOUT_SECONDS': String.fromEnvironment(
      'UPLOAD_RECEIVE_TIMEOUT_SECONDS',
    ),
    'NOTIFICATIONS_POLL_SECONDS': String.fromEnvironment(
      'NOTIFICATIONS_POLL_SECONDS',
    ),
    'IMAGE_MAX_SIDE_PX': String.fromEnvironment('IMAGE_MAX_SIDE_PX'),
    'IMAGE_JPEG_QUALITY': String.fromEnvironment('IMAGE_JPEG_QUALITY'),
  };

  /// URL por defecto de cada flavor cuando no se define `API_BASE_URL`.
  static String defaultApiBaseUrl(Flavor flavor) => switch (flavor) {
    // 10.0.2.2 = host desde el emulador Android; en iOS Simulator usar localhost vía API_BASE_URL.
    Flavor.dev => 'http://10.0.2.2:3000/api/v1',
    Flavor.staging => 'https://app.staging.example.invalid/api/v1',
    Flavor.prod => 'https://app.example.invalid/api/v1',
  };

  /// Configuración del [flavor] con las variables de compilación del proceso.
  factory AppConfig.forFlavor(Flavor flavor) =>
      AppConfig.parse(flavor, _compileTimeEnv);

  /// Construye y valida la configuración a partir de [env] (vacío o ausente = valor por defecto).
  /// Lanza [ConfigException] si un valor no es válido.
  factory AppConfig.parse(Flavor flavor, Map<String, String> env) {
    String? raw(String key) {
      final v = env[key]?.trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    int integer(String key, int fallback, {required int min, int? max}) {
      final v = raw(key);
      if (v == null) return fallback;
      final n = int.tryParse(v);
      if (n == null || n < min || (max != null && n > max)) {
        final range = max == null ? '>= $min' : 'entre $min y $max';
        throw ConfigException('$key debe ser un entero $range (valor: "$v")');
      }
      return n;
    }

    Duration seconds(String key, Duration fallback) =>
        Duration(seconds: integer(key, fallback.inSeconds, min: 1, max: 3600));

    final url = raw('API_BASE_URL') ?? defaultApiBaseUrl(flavor);
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        uri.host.isEmpty) {
      throw ConfigException(
        'API_BASE_URL debe ser una URL http(s) absoluta con prefijo /api/v1 (valor: "$url")',
      );
    }

    const d = AppConfig(flavor: Flavor.dev, apiBaseUrl: '');
    return AppConfig(
      flavor: flavor,
      apiBaseUrl: url,
      apiConnectTimeout: seconds(
        'API_CONNECT_TIMEOUT_SECONDS',
        d.apiConnectTimeout,
      ),
      apiReceiveTimeout: seconds(
        'API_RECEIVE_TIMEOUT_SECONDS',
        d.apiReceiveTimeout,
      ),
      apiSendTimeout: seconds('API_SEND_TIMEOUT_SECONDS', d.apiSendTimeout),
      uploadConnectTimeout: seconds(
        'UPLOAD_CONNECT_TIMEOUT_SECONDS',
        d.uploadConnectTimeout,
      ),
      uploadSendTimeout: seconds(
        'UPLOAD_SEND_TIMEOUT_SECONDS',
        d.uploadSendTimeout,
      ),
      uploadReceiveTimeout: seconds(
        'UPLOAD_RECEIVE_TIMEOUT_SECONDS',
        d.uploadReceiveTimeout,
      ),
      notificationsPollInterval: seconds(
        'NOTIFICATIONS_POLL_SECONDS',
        d.notificationsPollInterval,
      ),
      imageMaxSidePx: integer(
        'IMAGE_MAX_SIDE_PX',
        d.imageMaxSidePx,
        min: 256,
        max: 8192,
      ),
      imageJpegQuality: integer(
        'IMAGE_JPEG_QUALITY',
        d.imageJpegQuality,
        min: 1,
        max: 100,
      ),
    );
  }

  /// El dominio de ejemplo (`*.invalid`) de staging/prod significa "sin configurar": un build de
  /// release con esa URL nunca podría hablar con la API.
  bool get usesPlaceholderUrl =>
      Uri.parse(apiBaseUrl).host.endsWith('.invalid');
}
