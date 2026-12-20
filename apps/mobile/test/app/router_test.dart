import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/app/router.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';

import '../support/auth_fixtures.dart';

import 'package:gestiontm_mobile/features/auth/data/mappers/auth_mappers.dart';
import 'package:gestiontm_mobile/features/auth/domain/entities/auth_state.dart';

void main() {
  final authed = AuthAuthenticated(
    session: grant().session,
    me: meDataFromJson(meJson()),
  );
  const selecting = AuthSelectingWorkshop(selectionToken: 't', workshops: []);

  test('arranque y restauración fallida: splash', () {
    expect(redirectForAuth(const AuthUnknown(), '/orders'), AppRoutes.splash);
    expect(redirectForAuth(const AuthUnknown(), AppRoutes.splash), isNull);
    expect(
      redirectForAuth(
        const AuthRestoreFailed(ApiException.network()),
        '/orders/1',
      ),
      AppRoutes.splash,
    );
  });

  test('sin sesión: login desde cualquier ruta protegida', () {
    expect(
      redirectForAuth(const AuthUnauthenticated(), '/orders/1'),
      AppRoutes.login,
    );
    expect(
      redirectForAuth(const AuthUnauthenticated(), AppRoutes.login),
      isNull,
    );
  });

  test('selección de taller pendiente', () {
    expect(redirectForAuth(selecting, AppRoutes.login), AppRoutes.workshop);
    expect(redirectForAuth(selecting, AppRoutes.workshop), isNull);
  });

  test(
    'autenticado: sale de las pantallas públicas y no toca las protegidas',
    () {
      for (final r in [AppRoutes.splash, AppRoutes.login, AppRoutes.workshop]) {
        expect(redirectForAuth(authed, r), AppRoutes.orders, reason: r);
      }
      expect(redirectForAuth(authed, '/orders/1'), isNull);
      expect(redirectForAuth(authed, AppRoutes.orders), isNull);
    },
  );
}
