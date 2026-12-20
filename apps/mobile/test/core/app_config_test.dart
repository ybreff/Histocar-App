import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/config/app_config.dart';
import 'package:gestiontm_mobile/core/network/api_client.dart';

void main() {
  group('AppConfig.parse', () {
    test('sin variables usa la URL del flavor y los valores por defecto', () {
      final c = AppConfig.parse(Flavor.dev, const {});

      expect(c.apiBaseUrl, 'http://10.0.2.2:3000/api/v1');
      expect(c.apiConnectTimeout, const Duration(seconds: 15));
      expect(c.apiReceiveTimeout, const Duration(seconds: 30));
      expect(c.apiSendTimeout, const Duration(seconds: 30));
      expect(c.uploadConnectTimeout, const Duration(seconds: 20));
      expect(c.uploadSendTimeout, const Duration(minutes: 3));
      expect(c.uploadReceiveTimeout, const Duration(seconds: 30));
      expect(c.notificationsPollInterval, const Duration(seconds: 60));
      expect(c.imageMaxSidePx, 2560);
      expect(c.imageJpegQuality, 80);
    });

    test('cada flavor tiene su URL por defecto', () {
      expect(
        AppConfig.parse(Flavor.staging, const {}).apiBaseUrl,
        AppConfig.defaultApiBaseUrl(Flavor.staging),
      );
      expect(AppConfig.parse(Flavor.prod, const {}).isProd, isTrue);
      expect(AppConfig.parse(Flavor.dev, const {}).isProd, isFalse);
    });

    test('las variables sobrescriben los valores por defecto', () {
      final c = AppConfig.parse(Flavor.prod, const {
        'API_BASE_URL': 'https://api.taller.uy/api/v1',
        'API_CONNECT_TIMEOUT_SECONDS': '5',
        'API_RECEIVE_TIMEOUT_SECONDS': '45',
        'API_SEND_TIMEOUT_SECONDS': '50',
        'UPLOAD_CONNECT_TIMEOUT_SECONDS': '7',
        'UPLOAD_SEND_TIMEOUT_SECONDS': '600',
        'UPLOAD_RECEIVE_TIMEOUT_SECONDS': '12',
        'NOTIFICATIONS_POLL_SECONDS': '120',
        'IMAGE_MAX_SIDE_PX': '1600',
        'IMAGE_JPEG_QUALITY': '70',
      });

      expect(c.apiBaseUrl, 'https://api.taller.uy/api/v1');
      expect(c.apiConnectTimeout, const Duration(seconds: 5));
      expect(c.apiReceiveTimeout, const Duration(seconds: 45));
      expect(c.apiSendTimeout, const Duration(seconds: 50));
      expect(c.uploadConnectTimeout, const Duration(seconds: 7));
      expect(c.uploadSendTimeout, const Duration(seconds: 600));
      expect(c.uploadReceiveTimeout, const Duration(seconds: 12));
      expect(c.notificationsPollInterval, const Duration(seconds: 120));
      expect(c.imageMaxSidePx, 1600);
      expect(c.imageJpegQuality, 70);
    });

    test('un valor vacío o con espacios se trata como no definido', () {
      final c = AppConfig.parse(Flavor.dev, const {
        'API_BASE_URL': '  ',
        'NOTIFICATIONS_POLL_SECONDS': '',
      });

      expect(c.apiBaseUrl, AppConfig.defaultApiBaseUrl(Flavor.dev));
      expect(c.notificationsPollInterval, const Duration(seconds: 60));
    });

    test('rechaza una URL que no es http(s) absoluta', () {
      for (final bad in ['localhost:3000/api/v1', 'api/v1', 'ftp://x/api/v1']) {
        expect(
          () => AppConfig.parse(Flavor.dev, {'API_BASE_URL': bad}),
          throwsA(isA<ConfigException>()),
          reason: bad,
        );
      }
    });

    test('rechaza números inválidos o fuera de rango y nombra la variable', () {
      const invalid = {
        'API_CONNECT_TIMEOUT_SECONDS': 'abc',
        'API_RECEIVE_TIMEOUT_SECONDS': '0',
        'NOTIFICATIONS_POLL_SECONDS': '-5',
        'IMAGE_JPEG_QUALITY': '101',
        'IMAGE_MAX_SIDE_PX': '10',
      };
      for (final e in invalid.entries) {
        expect(
          () => AppConfig.parse(Flavor.dev, {e.key: e.value}),
          throwsA(
            isA<ConfigException>().having(
              (x) => x.message,
              'message',
              contains(e.key),
            ),
          ),
          reason: '${e.key}=${e.value}',
        );
      }
    });

    test('detecta la URL de ejemplo (*.invalid) como "sin configurar"', () {
      expect(AppConfig.parse(Flavor.prod, const {}).usesPlaceholderUrl, isTrue);
      expect(
        AppConfig.parse(Flavor.prod, const {
          'API_BASE_URL': 'https://api.taller.uy/api/v1',
        }).usesPlaceholderUrl,
        isFalse,
      );
    });

    test('forFlavor lee las variables de compilación (--dart-define)', () {
      // Sin define: valores por defecto. Con `--dart-define-from-file=env/example.json`: ese valor.
      const defined = String.fromEnvironment('API_BASE_URL');
      final c = AppConfig.forFlavor(Flavor.dev);

      expect(
        c.apiBaseUrl,
        defined.isEmpty ? AppConfig.defaultApiBaseUrl(Flavor.dev) : defined,
      );
    });
  });

  group('createDio / createUploadDio', () {
    const config = AppConfig(
      flavor: Flavor.dev,
      apiBaseUrl: 'http://x/api/v1',
      apiConnectTimeout: Duration(seconds: 3),
      apiReceiveTimeout: Duration(seconds: 4),
      apiSendTimeout: Duration(seconds: 5),
      uploadConnectTimeout: Duration(seconds: 6),
      uploadSendTimeout: Duration(seconds: 7),
      uploadReceiveTimeout: Duration(seconds: 8),
    );

    test('el cliente de la API toma URL y timeouts de la config', () {
      final dio = createDio(config);

      expect(dio.options.baseUrl, 'http://x/api/v1');
      expect(dio.options.connectTimeout, const Duration(seconds: 3));
      expect(dio.options.receiveTimeout, const Duration(seconds: 4));
      expect(dio.options.sendTimeout, const Duration(seconds: 5));
      expect(dio.options.headers['X-Client'], 'mobile');
    });

    test(
      'el cliente de subida usa sus propios timeouts y no tiene baseUrl',
      () {
        final dio = createUploadDio(config);

        expect(dio.options.baseUrl, isEmpty);
        expect(dio.options.connectTimeout, const Duration(seconds: 6));
        expect(dio.options.sendTimeout, const Duration(seconds: 7));
        expect(dio.options.receiveTimeout, const Duration(seconds: 8));
      },
    );
  });
}
