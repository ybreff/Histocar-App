import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/saved_login_stores.dart';
import 'package:gestiontm_mobile/features/auth/domain/entities/auth_entities.dart';
import 'package:gestiontm_mobile/features/auth/domain/repositories/biometric_authenticator.dart';
import 'package:gestiontm_mobile/features/auth/domain/repositories/saved_login_store.dart';
import 'package:gestiontm_mobile/features/auth/domain/usecases/biometric_access.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_fixtures.dart';
import '../../support/biometric_fakes.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';

const saved = SavedLogin(identifier: 'ana@taller.uy', password: 'correcta');

TestApp app({
  bool supported = true,
  SavedLogin? savedLogin,
  bool withSession = false,
  FakeBiometricAuthenticator? biometric,
}) {
  final api = FakeAuthRepository()
    ..onLogin = (identifier, password) async {
      if (password != 'correcta') throw status(401, 'INVALID_CREDENTIALS');
      return LoginSession(grant());
    }
    ..onRefresh = (_) async => grant();
  return TestApp(
    api: api,
    store: withSession ? InMemoryRefreshTokenStore('rt') : null,
    repo: FakeOrdersRepository([order(2)]),
    biometric: biometric ?? FakeBiometricAuthenticator(supported: supported),
    savedLogin: InMemorySavedLoginStore(savedLogin),
  );
}

Future<void> typeLogin(
  WidgetTester tester, {
  String password = 'correcta',
}) async {
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Email o usuario'),
    'ana@taller.uy',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Contraseña'),
    password,
  );
  await tester.tap(find.text('Ingresar'));
  await tester.pumpAndSettle();
}

void main() {
  group('BiometricAccess', () {
    late FakeBiometricAuthenticator auth;
    late InMemorySavedLoginStore store;
    late BiometricAccess access;

    setUp(() {
      auth = FakeBiometricAuthenticator(supported: true);
      store = InMemorySavedLoginStore();
      access = BiometricAccess(authenticator: auth, store: store);
    });

    test(
      'activar: guarda las credenciales solo si se confirma la huella',
      () async {
        auth.nextResult = BiometricResult.cancelled;
        expect(await access.enable(saved), isFalse);
        expect(await store.read(), isNull);

        auth.nextResult = BiometricResult.success;
        expect(await access.enable(saved), isTrue);
        expect((await store.read())!.password, 'correcta');
      },
    );

    test('las credenciales no se leen sin confirmar la huella', () async {
      await store.write(saved);
      auth.nextResult = BiometricResult.cancelled;
      expect(await access.readAfterAuthentication(), isNull);
      auth.nextResult = BiometricResult.unavailable;
      expect(await access.readAfterAuthentication(), isNull);
      auth.nextResult = BiometricResult.success;
      expect(
        (await access.readAfterAuthentication())!.identifier,
        'ana@taller.uy',
      );
    });

    test('forget borra lo guardado', () async {
      await store.write(saved);
      expect(await access.hasSavedLogin(), isTrue);
      await access.forget();
      expect(await access.hasSavedLogin(), isFalse);
    });
  });

  group('activar tras el login', () {
    testWidgets('ofrece la huella, la activa y guarda las credenciales', (
      tester,
    ) async {
      final t = app();
      await t.pump(tester);
      expect(find.text('Entrar con huella'), findsNothing);
      await typeLogin(tester);

      expect(find.text('¿Entrar con tu huella?'), findsOneWidget);
      await tester.tap(find.text('Activar'));
      await tester.pumpAndSettle();

      expect(t.biometric.authenticateCalls, 1); // confirma la huella al activar
      final stored = await t.savedLogin.read();
      expect(stored!.identifier, 'ana@taller.uy');
      expect(stored.password, 'correcta');
      expect(find.text('OT-000002'), findsOneWidget);
      // Recién entró con su clave: la app no se bloquea.
      expect(find.text('HistoCar está bloqueada'), findsNothing);
    });

    testWidgets('"Ahora no": no guarda nada', (tester) async {
      final t = app();
      await t.pump(tester);
      await typeLogin(tester);
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(await t.savedLogin.read(), isNull);
      expect(t.biometric.authenticateCalls, 0);
    });

    testWidgets('si no confirma la huella al activar: avisa y no guarda', (
      tester,
    ) async {
      final t = app();
      await t.pump(tester);
      await typeLogin(tester);
      t.biometric.nextResult = BiometricResult.cancelled;
      await tester.tap(find.text('Activar'));
      await tester.pumpAndSettle();
      expect(await t.savedLogin.read(), isNull);
      expect(
        find.textContaining('No se activó el acceso con huella'),
        findsOneWidget,
      );
    });

    testWidgets('teléfono sin huella ni bloqueo: no se ofrece', (tester) async {
      final t = app(supported: false);
      await t.pump(tester);
      await typeLogin(tester);
      expect(find.text('¿Entrar con tu huella?'), findsNothing);
      expect(find.text('OT-000002'), findsOneWidget);
    });

    testWidgets('credenciales incorrectas: no se ofrece nada', (tester) async {
      final t = app();
      await t.pump(tester);
      await typeLogin(tester, password: 'mala');
      expect(find.text('¿Entrar con tu huella?'), findsNothing);
    });
  });

  group('bloqueo al abrir la app', () {
    testWidgets(
      'con huella activada y sesión guardada: pide la huella y desbloquea',
      (tester) async {
        final bio = FakeBiometricAuthenticator(supported: true)
          ..nextResult = BiometricResult.cancelled;
        final t = app(savedLogin: saved, withSession: true, biometric: bio);
        await t.pump(tester);

        // Primer intento automático cancelado: queda la pantalla de bloqueo.
        expect(find.text('HistoCar está bloqueada'), findsOneWidget);
        expect(bio.authenticateCalls, 1);

        bio.nextResult = BiometricResult.success;
        await tester.tap(find.text('Desbloquear'));
        await tester.pumpAndSettle();
        expect(find.text('HistoCar está bloqueada'), findsNothing);
        expect(find.text('OT-000002'), findsOneWidget);
      },
    );

    testWidgets('huella correcta a la primera: entra directo', (tester) async {
      final t = app(savedLogin: saved, withSession: true);
      await t.pump(tester);
      expect(find.text('HistoCar está bloqueada'), findsNothing);
      expect(find.text('OT-000002'), findsOneWidget);
      expect(t.biometric.authenticateCalls, 1);
    });

    testWidgets('sin huella activada: no hay bloqueo ni se pide nada', (
      tester,
    ) async {
      final t = app(withSession: true);
      await t.pump(tester);
      expect(find.text('OT-000002'), findsOneWidget);
      expect(t.biometric.authenticateCalls, 0);
    });

    testWidgets('el contenido no se puede tocar mientras está bloqueada', (
      tester,
    ) async {
      final bio = FakeBiometricAuthenticator(supported: true)
        ..nextResult = BiometricResult.cancelled;
      final t = app(savedLogin: saved, withSession: true, biometric: bio);
      await t.pump(tester);
      await tester.tap(find.text('OT-000002'), warnIfMissed: false);
      await tester.pumpAndSettle();
      // Sigue en la lista: el toque no llegó a la orden.
      expect(find.text('HistoCar está bloqueada'), findsOneWidget);
      expect(find.text('Ruido en el tren delantero'), findsNothing);
    });

    testWidgets(
      '"Cerrar sesión" desde el bloqueo borra la huella y vuelve al login',
      (tester) async {
        final bio = FakeBiometricAuthenticator(supported: true)
          ..nextResult = BiometricResult.cancelled;
        final t = app(savedLogin: saved, withSession: true, biometric: bio);
        await t.pump(tester);
        await tester.tap(find.text('Cerrar sesión'));
        await tester.pumpAndSettle();
        expect(await t.savedLogin.read(), isNull);
        expect(find.text('Ingresá a tu taller'), findsOneWidget);
        expect(find.text('Entrar con huella'), findsNothing);
      },
    );
  });

  group('entrar con huella (sesión vencida)', () {
    testWidgets('al abrir intenta entrar solo con las credenciales guardadas', (
      tester,
    ) async {
      final t = app(savedLogin: saved);
      await t.pump(tester);
      expect(t.biometric.authenticateCalls, 1);
      expect(find.text('OT-000002'), findsOneWidget);
      expect(find.text('HistoCar está bloqueada'), findsNothing);
    });

    testWidgets(
      'si cancela la huella: queda el login con el botón para reintentar',
      (tester) async {
        final bio = FakeBiometricAuthenticator(supported: true)
          ..nextResult = BiometricResult.cancelled;
        final t = app(savedLogin: saved, biometric: bio);
        await t.pump(tester);
        expect(find.text('Ingresá a tu taller'), findsOneWidget);
        expect(find.text('Entrar con huella'), findsOneWidget);

        bio.nextResult = BiometricResult.success;
        await tester.tap(find.text('Entrar con huella'));
        await tester.pumpAndSettle();
        expect(find.text('OT-000002'), findsOneWidget);
      },
    );

    testWidgets('la contraseña cambió: borra la huella y pide la clave', (
      tester,
    ) async {
      final t = app(
        savedLogin: const SavedLogin(
          identifier: 'ana@taller.uy',
          password: 'vieja',
        ),
      );
      await t.pump(tester);
      expect(find.textContaining('Tu contraseña cambió'), findsOneWidget);
      expect(await t.savedLogin.read(), isNull);
      expect(find.text('Entrar con huella'), findsNothing);
      expect(find.text('Ingresá a tu taller'), findsOneWidget);
    });

    testWidgets('sin red: conserva la huella y muestra el error', (
      tester,
    ) async {
      final t = app(savedLogin: saved);
      t.api.onLogin = (_, _) async => throw const ApiException.network();
      await t.pump(tester);
      expect(find.textContaining('No pudimos conectarnos'), findsOneWidget);
      expect(await t.savedLogin.read(), isNotNull);
      expect(find.text('Entrar con huella'), findsOneWidget);
    });
  });

  group('desactivar', () {
    testWidgets('el menú de la cuenta desactiva y borra las credenciales', (
      tester,
    ) async {
      final t = app(savedLogin: saved, withSession: true);
      await t.pump(tester);
      await tester.tap(find.byTooltip('Cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desactivar acceso con huella'));
      await tester.pumpAndSettle();
      expect(await t.savedLogin.read(), isNull);
      expect(find.text('Acceso con huella desactivado.'), findsOneWidget);
      await tester.tap(find.byTooltip('Cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Desactivar acceso con huella'), findsNothing);
    });

    testWidgets('cerrar sesión a propósito borra las credenciales', (
      tester,
    ) async {
      final t = app(savedLogin: saved, withSession: true);
      await t.pump(tester);
      await tester.tap(find.byTooltip('Cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(await t.savedLogin.read(), isNull);
      expect(find.text('Entrar con huella'), findsNothing);
      expect(find.text('Ingresá a tu taller'), findsOneWidget);
    });

    testWidgets(
      'si el teléfono ya no tiene bloqueo de pantalla, se descartan',
      (tester) async {
        final t = app(supported: false, savedLogin: saved, withSession: true);
        await t.pump(tester);
        expect(await t.savedLogin.read(), isNull);
        expect(find.text('OT-000002'), findsOneWidget);
      },
    );
  });
}
