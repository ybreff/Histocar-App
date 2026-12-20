import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gestiontm_mobile/features/auth/domain/entities/auth_entities.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';

import 'package:gestiontm_mobile/core/error/api_exception.dart';

import '../support/auth_fixtures.dart';
import '../support/order_fixtures.dart';
import '../support/pump_app.dart';

void main() {
  TestApp loggedOutApp({FakeOrdersRepository? repo}) {
    final api = FakeAuthRepository()
      ..onLogin = (email, password) async {
        if (password != 'correcta') throw status(401, 'INVALID_CREDENTIALS');
        return LoginSession(grant());
      }
      ..onRefresh = (_) async => grant();
    return TestApp(
      api: api,
      repo:
          repo ??
          FakeOrdersRepository([
            order(2, status: WorkOrderStatus.inRepair),
            order(1),
          ]),
    );
  }

  testWidgets('sin sesión guardada: muestra el acceso', (tester) async {
    await loggedOutApp().pump(tester);
    expect(find.text('Ingresá a tu taller'), findsOneWidget);
  });

  testWidgets('credenciales incorrectas: muestra el error en español', (
    tester,
  ) async {
    await loggedOutApp().pump(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email o usuario'),
      'ana@taller.uy',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Contraseña'),
      'mala',
    );
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
    expect(
      find.text('El email o la contraseña no son correctos.'),
      findsOneWidget,
    );
    expect(find.text('Órdenes'), findsNothing);
  });

  testWidgets('validación local: no llama a la API con campos vacíos', (
    tester,
  ) async {
    final app = loggedOutApp();
    await app.pump(tester);
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
    expect(
      find.text('Ingresá tu email o tu usuario (usuario@taller).'),
      findsOneWidget,
    );
    expect(find.text('Ingresá tu contraseña.'), findsOneWidget);
  });

  testWidgets('login correcto: lista de órdenes del mecánico con assigned=me', (
    tester,
  ) async {
    final app = loggedOutApp();
    await app.pump(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email o usuario'),
      'ana@taller.uy',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Contraseña'),
      'correcta',
    );
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();

    expect(find.text('OT-000002'), findsOneWidget);
    expect(find.text('OT-000001'), findsOneWidget);
    expect(find.text('Juan Gómez'), findsWidgets);
    expect(app.repo.calls.first['assigned'], 'me');
    // El técnico no ve el filtro "Solo mías" (siempre son las suyas).
    expect(find.text('Solo mías'), findsNothing);
    expect(await app.store.read(), 'refresh-1');
  });

  testWidgets('sesión guardada: entra directo a las órdenes', (tester) async {
    final app = loggedOutApp();
    final withToken = TestApp(
      api: app.api,
      store: InMemoryRefreshTokenStore('refresh-0'),
      repo: app.repo,
    );
    await withToken.pump(tester);
    expect(find.text('OT-000002'), findsOneWidget);
    expect(find.text('Ingresá a tu taller'), findsNothing);
  });

  testWidgets(
    'sesión guardada pero sin red: pantalla de reintento, sin perder la sesión',
    (tester) async {
      final app = loggedOutApp();
      app.api.onRefresh = (_) async => throw const ApiException.network();
      final withToken = TestApp(
        api: app.api,
        store: InMemoryRefreshTokenStore('refresh-0'),
        repo: app.repo,
      );
      await withToken.pump(tester);
      expect(find.text('No pudimos abrir tu sesión'), findsOneWidget);
      expect(await withToken.store.read(), 'refresh-0');

      app.api.onRefresh = (_) async => grant();
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('OT-000002'), findsOneWidget);
    },
  );

  testWidgets('filtro por estado envía status a la API', (tester) async {
    final app = loggedOutApp();
    final withToken = TestApp(
      api: app.api,
      store: InMemoryRefreshTokenStore('refresh-0'),
      repo: app.repo,
    );
    await withToken.pump(tester);
    await tester.tap(find.widgetWithText(FilterChip, 'En reparación'));
    await tester.pumpAndSettle();
    expect(app.repo.calls.last['status'], WorkOrderStatus.inRepair);
    expect(find.text('OT-000002'), findsOneWidget);
    expect(find.text('OT-000001'), findsNothing);
  });

  testWidgets('sin órdenes: estado vacío del mecánico', (tester) async {
    final app = loggedOutApp(repo: FakeOrdersRepository([]));
    final withToken = TestApp(
      api: app.api,
      store: InMemoryRefreshTokenStore('refresh-0'),
      repo: app.repo,
    );
    await withToken.pump(tester);
    expect(find.text('No tenés órdenes asignadas'), findsOneWidget);
  });

  testWidgets('error de red al listar: mensaje y reintento', (tester) async {
    final repo = FakeOrdersRepository([order(1)])
      ..error = const ApiException.network();
    final app = loggedOutApp(repo: repo);
    final withToken = TestApp(
      api: app.api,
      store: InMemoryRefreshTokenStore('refresh-0'),
      repo: repo,
    );
    await withToken.pump(tester);
    expect(find.text('No pudimos cargar las órdenes'), findsOneWidget);
    expect(find.textContaining('No pudimos conectarnos'), findsOneWidget);
    repo.error = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('OT-000001'), findsOneWidget);
  });

  testWidgets('detalle: cabecera, resumen, ítems e historial', (tester) async {
    final repo = FakeOrdersRepository(
      [order(2, status: WorkOrderStatus.inRepair)],
      historyEntries: [
        {
          'id': 'h1',
          'fromStatus': 'RECEIVED',
          'toStatus': 'DIAGNOSING',
          'note': 'Se revisó el tren',
          'publicNote': null,
          'changedBy': {'userId': 'u1', 'fullName': 'Ana Pérez'},
          'changedAt': '2026-12-02T15:00:00.000Z',
        },
      ],
    );
    final app = loggedOutApp(repo: repo);
    final withToken = TestApp(
      api: app.api,
      store: InMemoryRefreshTokenStore('refresh-0'),
      repo: repo,
    );
    await withToken.pump(tester);

    await tester.tap(find.text('OT-000002'));
    await tester.pumpAndSettle();
    expect(find.text('SBD1357 · Toyota Hilux 2018'), findsOneWidget);
    expect(find.text('Ruido en el tren delantero'), findsOneWidget);
    expect(find.text('Rótula gastada'), findsOneWidget);
    expect(find.text('Sin datos'), findsOneWidget); // nota pública vacía

    await tester.tap(find.text('Ítems'));
    await tester.pumpAndSettle();
    expect(find.text('Cambio de rótula'), findsOneWidget);
    expect(find.text('Mano de obra · Cantidad 1,5'), findsOneWidget);
    expect(find.text('Repuesto · Cantidad 2'), findsOneWidget);

    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.text('Nota interna: Se revisó el tren'), findsOneWidget);
    expect(find.textContaining('02/12/2026 12:00 · Ana Pérez'), findsOneWidget);
  });

  testWidgets('orden fuera de alcance (404): sin botón de reintento', (
    tester,
  ) async {
    final repo = FakeOrdersRepository([
      order(2, status: WorkOrderStatus.inRepair),
    ]);
    final app = loggedOutApp(repo: repo);
    final withToken = TestApp(
      api: app.api,
      store: InMemoryRefreshTokenStore('refresh-0'),
      repo: repo,
    );
    await withToken.pump(tester);
    repo.error = status(404, 'WORK_ORDER_NOT_FOUND');
    await tester.tap(find.text('OT-000002'));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar la orden'), findsOneWidget);
    expect(
      find.textContaining('No encontramos lo que buscabas'),
      findsOneWidget,
    );
    expect(find.text('Reintentar'), findsNothing);
  });

  testWidgets(
    'cerrar sesión: vuelve al acceso con aviso y borra la credencial',
    (tester) async {
      final app = loggedOutApp();
      final withToken = TestApp(
        api: app.api,
        store: InMemoryRefreshTokenStore('refresh-0'),
        repo: app.repo,
      );
      await withToken.pump(tester);
      await tester.tap(find.byTooltip('Cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Pérez'), findsWidgets);
      expect(find.textContaining('Taller Uno · Mecánico'), findsOneWidget);
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresá a tu taller'), findsOneWidget);
      expect(find.text('Cerraste sesión.'), findsOneWidget);
      expect(await withToken.store.read(), isNull);
      expect(app.api.logoutCalls, 1);
    },
  );
}
