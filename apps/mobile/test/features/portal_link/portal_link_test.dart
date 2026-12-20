import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';

import '../../support/auth_fixtures.dart';
import '../../support/documents_portal_fakes.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';

const manager = [...technicianPermissions, 'portal_link.manage'];

Future<TestApp> openSummary(
  WidgetTester tester, {
  FakePortalLinkRepository? portal,
  List<String> permissions = manager,
}) async {
  final app = TestApp(
    api: FakeAuthRepository()..onRefresh = (_) async => grant(),
    store: InMemoryRefreshTokenStore('rt'),
    repo: FakeOrdersRepository(
      [order(2, status: WorkOrderStatus.inRepair)],
      detail: {...orderDetailJson(number: 2), 'allowedTransitions': <String>[]},
    ),
    permissions: permissions,
    role: 'RECEPTIONIST',
    portal: portal,
  );
  await app.pump(tester);
  await tester.tap(find.text('OT-000002'));
  await tester.pumpAndSettle();
  tester.view.physicalSize = const Size(
    1000,
    8000,
  ); // el bloque está al final de una lista perezosa
  await tester.pumpAndSettle();
  return app;
}

void main() {
  testWidgets('sin portal_link.manage no aparece el bloque', (tester) async {
    await openSummary(tester, permissions: technicianPermissions);
    expect(find.text('Enlace del cliente'), findsNothing);
  });

  testWidgets('sin enlace: invita a generarlo', (tester) async {
    await openSummary(tester);
    expect(find.text('Enlace del cliente'), findsOneWidget);
    expect(
      find.text('Todavía no generaste un enlace para esta orden.'),
      findsOneWidget,
    );
    expect(find.text('Generar enlace'), findsOneWidget);
  });

  testWidgets(
    'generar: muestra el enlace UNA vez con copiar, compartir y WhatsApp',
    (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final app = await openSummary(tester);
      await tester.tap(find.text('Generar enlace'));
      await tester.pumpAndSettle();

      expect(app.portal.keys.single, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(find.text('https://seguimiento.test/#token1'), findsOneWidget);
      expect(find.textContaining('se muestra una sola vez'), findsOneWidget);
      expect(find.text('Activo hasta el 04/01/2027'), findsOneWidget);

      await tester.tap(find.text('Copiar enlace'));
      await tester.pump();
      expect(find.text('Enlace copiado'), findsOneWidget);
      expect(
        copied.single,
        'https://seguimiento.test/#token1',
      ); // se copia el enlace completo

      await tester.tap(find.text('Compartir por WhatsApp'));
      await tester.pump();
      expect(app.launcher.urls.single, 'https://wa.me/59899123456?text=hola');

      await tester.tap(find.text('Compartir').last);
      await tester.pump();
      expect(
        app.launcher.sharedTexts.single,
        contains('https://seguimiento.test/#token1'),
      );

      await tester.tap(find.text('Ya lo copié'));
      await tester.pumpAndSettle();
      expect(
        find.text('https://seguimiento.test/#token1'),
        findsNothing,
      ); // ya no se puede volver a ver
      expect(find.text('Activo hasta el 04/01/2027'), findsOneWidget);
    },
  );

  testWidgets('si WhatsApp no se puede abrir, avisa', (tester) async {
    final app = await openSummary(tester);
    app.launcher.openUrlResult = false;
    await tester.tap(find.text('Generar enlace'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compartir por WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No pudimos abrir WhatsApp'), findsOneWidget);
  });

  testWidgets(
    'enlace activo: aperturas, regenerar con confirmación y clave nueva',
    (tester) async {
      final portal = FakePortalLinkRepository(active: true)
        ..expiresAt = '2027-01-04T15:00:00.000Z';
      final app = await openSummary(tester, portal: portal);
      expect(find.text('Activo hasta el 04/01/2027'), findsOneWidget);
      expect(find.text('El cliente todavía no lo abrió.'), findsOneWidget);
      expect(find.text('Aperturas: 3'), findsOneWidget);
      expect(find.text('Generar enlace'), findsNothing);

      // Cancelar la confirmación no genera nada.
      await tester.tap(find.text('Generar un enlace nuevo'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('El enlace anterior deja de funcionar'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(app.portal.created, 0);

      await tester.tap(find.text('Generar un enlace nuevo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, generar uno nuevo'));
      await tester.pumpAndSettle();
      expect(app.portal.created, 1);
      expect(find.text('https://seguimiento.test/#token1'), findsOneWidget);
    },
  );

  testWidgets('revocar: confirma, revoca y queda "Revocado"', (tester) async {
    final portal = FakePortalLinkRepository(active: true)
      ..expiresAt = '2027-01-04T15:00:00.000Z';
    final app = await openSummary(tester, portal: portal);
    await tester.tap(find.text('Revocar enlace'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('El cliente deja de ver el seguimiento'),
      findsOneWidget,
    );
    await tester.tap(find.text('Sí, revocar'));
    await tester.pumpAndSettle();
    expect(app.portal.calls, contains('revoke'));
    expect(find.text('Revocado'), findsOneWidget);
    expect(find.text('Generar enlace'), findsOneWidget);
  });

  testWidgets('enlace vencido: se infiere por la fecha', (tester) async {
    final portal = FakePortalLinkRepository()
      ..expiresAt = '2020-01-04T15:00:00.000Z';
    await openSummary(tester, portal: portal);
    expect(find.text('Vencido el 04/01/2020'), findsOneWidget);
  });

  testWidgets(
    'falla al generar: aviso y el reintento usa la MISMA clave (devuelve el mismo enlace)',
    (tester) async {
      final app = await openSummary(tester);
      app.portal.createError = const ApiException.network();
      await tester.tap(find.text('Generar enlace'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No pudimos conectarnos'), findsOneWidget);
      await tester.tap(find.text('Generar enlace'));
      await tester.pumpAndSettle();
      expect(app.portal.keys, hasLength(2));
      expect(app.portal.keys[0], app.portal.keys[1]);
      expect(find.text('https://seguimiento.test/#token1'), findsOneWidget);
    },
  );

  testWidgets('no se pudo consultar el estado: aviso con reintento', (
    tester,
  ) async {
    final portal = FakePortalLinkRepository()
      ..statusError = const ApiException.network();
    await openSummary(tester, portal: portal);
    expect(find.text('No pudimos consultar el enlace.'), findsOneWidget);
    portal.statusError = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Generar enlace'), findsOneWidget);
  });
}
