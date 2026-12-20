import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/domain/entities/auth_entities.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/features/auth/domain/usecases/session_manager.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';

import '../../support/auth_fixtures.dart';

import 'package:gestiontm_mobile/features/auth/data/mappers/auth_mappers.dart';
import 'package:gestiontm_mobile/features/auth/domain/entities/auth_state.dart';

void main() {
  late FakeAuthRepository api;
  late InMemoryRefreshTokenStore store;
  late SessionManager manager;

  SessionManager build([String? token]) {
    store = InMemoryRefreshTokenStore(token);
    manager = SessionManager(
      api: api,
      store: store,
      raceRetryDelay: const Duration(milliseconds: 1),
    );
    return manager;
  }

  setUp(() => api = FakeAuthRepository());
  tearDown(() => manager.dispose());

  group('restore', () {
    test('sin credencial guardada: no autenticado', () async {
      await build().restore();
      expect(manager.state.value, isA<AuthUnauthenticated>());
      expect(api.refreshCalls, 0);
    });

    test(
      'credencial válida: autenticado con permisos y rota la credencial',
      () async {
        api.onRefresh = (_) async => grant(refresh: 'refresh-2');
        await build('refresh-1').restore();
        final s = manager.state.value as AuthAuthenticated;
        expect(s.role, MembershipRole.technician);
        expect(s.me.can('work_orders.read'), isTrue);
        expect(manager.accessToken, 'access-1');
        expect(await store.read(), 'refresh-2');
      },
    );

    test('401 en el refresh: sesión expirada y credencial borrada', () async {
      api.onRefresh = (_) async => throw status(401, 'INVALID_REFRESH_TOKEN');
      await build('refresh-1').restore();
      expect(
        (manager.state.value as AuthUnauthenticated).reason,
        SignOutReason.expired,
      );
      expect(await store.read(), isNull);
    });

    test('sin red: AuthRestoreFailed y la credencial se conserva', () async {
      api.onRefresh = (_) async => throw const ApiException.network();
      await build('refresh-1').restore();
      expect(manager.state.value, isA<AuthRestoreFailed>());
      expect(await store.read(), 'refresh-1');
    });

    test('5xx y 429 no cierran sesión', () async {
      for (final code in [503, 429]) {
        api.onRefresh = (_) async => throw status(code);
        await build('refresh-1').restore();
        expect(manager.state.value, isA<AuthRestoreFailed>(), reason: '$code');
        expect(await store.read(), 'refresh-1');
        manager.dispose();
      }
      build(); // para el tearDown
    });
  });

  group('refreshAccessToken', () {
    test(
      'single-flight: llamadas concurrentes comparten un solo refresh',
      () async {
        final gate = Completer<void>();
        api.onRefresh = (_) async {
          await gate.future;
          return grant(access: 'access-2', refresh: 'refresh-2');
        };
        build('refresh-1');
        final a = manager.refreshAccessToken();
        final b = manager.refreshAccessToken();
        final c = manager.refreshAccessToken();
        gate.complete();
        expect(await Future.wait([a, b, c]), everyElement(RefreshOutcome.ok));
        expect(api.refreshCalls, 1);
        expect(manager.accessToken, 'access-2');
      },
    );

    test('REFRESH_RACE se reintenta una vez', () async {
      var n = 0;
      api.onRefresh = (_) async {
        if (n++ == 0) throw status(401, 'REFRESH_RACE');
        return grant(refresh: 'refresh-2');
      };
      build('refresh-1');
      expect(await manager.refreshAccessToken(), RefreshOutcome.ok);
      expect(api.refreshCalls, 2);
    });

    test('REFRESH_RACE persistente: no queda en bucle', () async {
      api.onRefresh = (_) async => throw status(401, 'REFRESH_RACE');
      build('refresh-1');
      expect(await manager.refreshAccessToken(), RefreshOutcome.expired);
      expect(api.refreshCalls, 2);
    });

    test(
      'estando autenticado, un fallo transitorio NO cambia el estado',
      () async {
        api.onRefresh = (_) async => grant();
        build('refresh-1');
        await manager.restore();
        api.onRefresh = (_) async => throw const ApiException.network();
        expect(await manager.refreshAccessToken(), RefreshOutcome.transient);
        expect(manager.state.value, isA<AuthAuthenticated>());
      },
    );
  });

  group('login', () {
    test('sesión directa: guarda credencial y queda autenticado', () async {
      api.onLogin = (_, _) async => LoginSession(grant(refresh: 'rt'));
      build();
      await manager.login('  a@b.uy ', 'x');
      expect(manager.state.value, isA<AuthAuthenticated>());
      expect(await store.read(), 'rt');
    });

    test('varios talleres: selección y luego sesión', () async {
      final choice = workshopChoiceFromJson({
        'membershipId': 'm1',
        'workshopId': 'w1',
        'workshopName': 'Taller Uno',
        'workshopStatus': 'ACTIVE',
        'role': 'TECHNICIAN',
      });
      api.onLogin = (_, _) async =>
          LoginWorkshopSelection(selectionToken: 'sel', workshops: [choice]);
      api.onSelect = (token, workshopId) async {
        expect(token, 'sel');
        expect(workshopId, 'w1');
        return grant(refresh: 'rt2');
      };
      build();
      await manager.login('a@b.uy', 'x');
      expect(manager.state.value, isA<AuthSelectingWorkshop>());
      await manager.selectWorkshop('w1');
      expect(manager.state.value, isA<AuthAuthenticated>());
      expect(await store.read(), 'rt2');
    });

    test(
      'credenciales inválidas: propaga el error y no cambia el estado',
      () async {
        api.onLogin = (_, _) async => throw status(401, 'INVALID_CREDENTIALS');
        build();
        await expectLater(
          manager.login('a@b.uy', 'mala'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'INVALID_CREDENTIALS',
            ),
          ),
        );
        expect(manager.state.value, isA<AuthUnknown>());
      },
    );
  });

  test('logout: avisa al servidor, limpia credencial y token', () async {
    api.onRefresh = (_) async => grant();
    build('refresh-1');
    await manager.restore();
    await manager.logout();
    expect(api.logoutCalls, 1);
    expect(await store.read(), isNull);
    expect(manager.accessToken, isNull);
    expect(
      (manager.state.value as AuthUnauthenticated).reason,
      SignOutReason.loggedOut,
    );
  });

  test('logout sin red igualmente limpia lo local', () async {
    api.onRefresh = (_) async => grant();
    api.onLogout = (_) async => throw const ApiException.network();
    build('refresh-1');
    await manager.restore();
    await manager.logout();
    expect(await store.read(), isNull);
    expect(manager.state.value, isA<AuthUnauthenticated>());
  });
}
