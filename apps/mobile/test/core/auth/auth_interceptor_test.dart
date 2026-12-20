import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/interceptors/auth_interceptor.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/features/auth/domain/usecases/session_manager.dart';
import 'package:gestiontm_mobile/core/config/app_config.dart';
import 'package:gestiontm_mobile/core/network/api_client.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';

import '../../support/auth_fixtures.dart';
import '../../support/fake_adapter.dart';

import 'package:gestiontm_mobile/features/auth/domain/entities/auth_state.dart';

void main() {
  late FakeAuthRepository authRepository;
  late SessionManager session;
  late FakeAdapter adapter;
  late Dio dio;

  setUp(() async {
    authRepository = FakeAuthRepository()
      ..onRefresh = (_) async => grant(access: 'access-2', refresh: 'rt-2');
    session = SessionManager(
      api: authRepository,
      store: InMemoryRefreshTokenStore('rt-1'),
    );
    await session.restore(); // access-2 tras el primer refresh
    authRepository.refreshCalls = 0;
    adapter = FakeAdapter((_) => const FakeResponse(200, {'ok': true}));
    dio = createDio(
      const AppConfig(flavor: Flavor.dev, apiBaseUrl: 'http://x/api/v1'),
      interceptors: (d) => [AuthInterceptor(session: session, dio: d)],
    )..httpClientAdapter = adapter;
  });

  tearDown(() => session.dispose());

  test('añade el Bearer a cada solicitud', () async {
    await dio.get<dynamic>('/work-orders');
    expect(adapter.requests.single.headers['Authorization'], 'Bearer access-2');
  });

  test('401: renueva una vez y reintenta con el token nuevo', () async {
    authRepository.onRefresh = (_) async =>
        grant(access: 'access-3', refresh: 'rt-3');
    var first = true;
    adapter.handler = (o) {
      if (first) {
        first = false;
        return const FakeResponse(401, {'code': 'TOKEN_EXPIRED'});
      }
      return const FakeResponse(200, {'ok': true});
    };
    final res = await dio.get<dynamic>('/work-orders');
    expect(res.statusCode, 200);
    expect(authRepository.refreshCalls, 1);
    expect(adapter.requests.last.headers['Authorization'], 'Bearer access-3');
  });

  test('401 concurrentes comparten un solo refresh', () async {
    var bearers = <String>[];
    adapter.handler = (o) {
      final auth = '${o.headers['Authorization']}';
      bearers.add(auth);
      return auth == 'Bearer access-2'
          ? const FakeResponse(401, {'code': 'TOKEN_EXPIRED'})
          : const FakeResponse(200, {'ok': true});
    };
    authRepository.onRefresh = (_) async =>
        grant(access: 'access-3', refresh: 'rt-3');
    await Future.wait([
      dio.get<dynamic>('/a'),
      dio.get<dynamic>('/b'),
      dio.get<dynamic>('/c'),
    ]);
    expect(authRepository.refreshCalls, 1);
    expect(bearers.where((b) => b == 'Bearer access-3'), hasLength(3));
  });

  test('si el reintento vuelve a dar 401 no entra en bucle', () async {
    adapter.handler = (_) => const FakeResponse(401, {'code': 'TOKEN_EXPIRED'});
    authRepository.onRefresh = (_) async =>
        grant(access: 'access-3', refresh: 'rt-3');
    await expectLater(
      dio.get<dynamic>('/x'),
      throwsA(
        isA<DioException>().having(
          (e) => e.error,
          'error',
          isA<ApiException>(),
        ),
      ),
    );
    expect(authRepository.refreshCalls, 1);
  });

  test('refresh que expira: el 401 original llega como ApiException y cierra sesión', () async {
    adapter.handler = (_) => const FakeResponse(401, {'code': 'TOKEN_EXPIRED'});
    authRepository.onRefresh = (_) async =>
        throw status(401, 'INVALID_REFRESH_TOKEN');
    await expectLater(
      dio.get<dynamic>('/x'),
      throwsA(
        isA<DioException>().having(
          (e) => (e.error as ApiException).isUnauthorized,
          'isUnauthorized',
          isTrue,
        ),
      ),
    );
    expect(session.state.value, isA<AuthUnauthenticated>());
  });

  test('errores no 401 no disparan refresh', () async {
    adapter.handler = (_) =>
        const FakeResponse(404, {'code': 'WORK_ORDER_NOT_FOUND'});
    await expectLater(dio.get<dynamic>('/x'), throwsA(isA<DioException>()));
    expect(authRepository.refreshCalls, 0);
  });
}
