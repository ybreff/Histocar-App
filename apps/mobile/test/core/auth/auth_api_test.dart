import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:gestiontm_mobile/features/auth/domain/entities/auth_entities.dart';
import 'package:gestiontm_mobile/core/network/api_client.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';

import '../../support/auth_fixtures.dart';
import '../../support/fake_adapter.dart';

void main() {
  group('parseSessionCookie', () {
    test('extrae el valor de __session', () {
      expect(
        parseSessionCookie([
          'other=1; Path=/',
          '__session=abc123; Max-Age=1209600; Path=/api/v1/auth; HttpOnly; Secure; SameSite=Strict',
        ]),
        'abc123',
      );
    });

    test('cookie borrada: vacío', () {
      expect(
        parseSessionCookie([
          '__session=; Path=/api/v1/auth; Expires=Thu, 01 Jan 1970',
        ]),
        '',
      );
      expect(parseSessionCookie(['__session=zzz; Max-Age=0']), '');
    });

    test('sin __session: null', () {
      expect(parseSessionCookie(null), isNull);
      expect(parseSessionCookie(['x=1']), isNull);
    });
  });

  group('DioAuthRepository (puente de cookie)', () {
    late FakeAdapter adapter;
    late DioAuthRepository api;

    setUp(() {
      adapter = FakeAdapter((_) => const FakeResponse(500));
      final dio = Dio(BaseOptions(baseUrl: 'http://x/api/v1'))
        ..httpClientAdapter = adapter
        ..interceptors.add(ProblemDetailsInterceptor());
      api = DioAuthRepository(dio);
    });

    test('login con sesión toma el refresh token del Set-Cookie', () async {
      adapter.handler = (_) => FakeResponse(200, sessionJson(), {
        'set-cookie': ['__session=rt-1; Path=/api/v1/auth; HttpOnly'],
      });
      final r = await api.login('a@b.uy', 'x');
      r as LoginSession;
      expect(r.grant.refreshToken, 'rt-1');
      expect(r.grant.session.accessToken, 'access-1');
      expect(adapter.requests.single.data, {
        'identifier': 'a@b.uy',
        'password': 'x',
      });
    });

    test('login con varios talleres devuelve la selección', () async {
      adapter.handler = (_) => const FakeResponse(200, {
        'requiresWorkshopSelection': true,
        'selectionToken': 'sel',
        'workshops': [
          {
            'membershipId': 'm1',
            'workshopId': 'w1',
            'workshopName': 'Uno',
            'workshopStatus': 'ACTIVE',
            'role': 'ADMIN',
          },
        ],
      });
      final r = await api.login('a@b.uy', 'x') as LoginWorkshopSelection;
      expect(r.selectionToken, 'sel');
      expect(r.workshops.single.role, MembershipRole.admin);
    });

    test('refresh reenvía la cookie a mano y rota el token', () async {
      adapter.handler = (_) =>
          FakeResponse(200, sessionJson(accessToken: 'access-2'), {
            'set-cookie': ['__session=rt-2; Path=/api/v1/auth'],
          });
      final g = await api.refresh('rt-1');
      expect(adapter.requests.single.headers['Cookie'], '__session=rt-1');
      expect(g.refreshToken, 'rt-2');
    });

    test('éxito sin Set-Cookie es un error (no se puede rotar)', () async {
      adapter.handler = (_) => FakeResponse(200, sessionJson());
      await expectLater(
        api.refresh('rt-1'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'NO_REFRESH_COOKIE',
          ),
        ),
      );
    });

    test('errores problem+json llegan como ApiException', () async {
      adapter.handler = (_) => const FakeResponse(401, {
        'code': 'INVALID_CREDENTIALS',
        'requestId': 'r1',
      });
      await expectLater(
        api.login('a@b.uy', 'mala'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'INVALID_CREDENTIALS',
          ),
        ),
      );
    });

    test('me envía Bearer y parsea permisos', () async {
      adapter.handler = (_) =>
          FakeResponse(200, meJson(permissions: ['work_orders.read']));
      final me = await api.me('tok');
      expect(adapter.requests.single.headers['Authorization'], 'Bearer tok');
      expect(me.can('work_orders.read'), isTrue);
      expect(me.can('work_orders.create'), isFalse);
    });

    test('logout manda la cookie y tolera 204', () async {
      adapter.handler = (_) => const FakeResponse(204);
      await api.logout('rt-1');
      expect(adapter.requests.single.headers['Cookie'], '__session=rt-1');
    });
  });
}
