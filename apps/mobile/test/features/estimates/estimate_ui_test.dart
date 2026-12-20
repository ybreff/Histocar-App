import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_fixtures.dart';
import '../../support/estimate_fakes.dart';
import '../../support/estimates_repo_fake.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';

const staff = [
  ...technicianPermissions,
  'estimates.read',
  'estimates.write',
  'estimates.decide',
];

Future<TestApp> openEstimates(
  WidgetTester tester, {
  List<Map<String, dynamic>>? estimates,
  List<String> permissions = staff,
  String status = 'DIAGNOSING',
}) async {
  final app = TestApp(
    api: FakeAuthRepository()..onRefresh = (_) async => grant(),
    store: InMemoryRefreshTokenStore('rt'),
    repo: FakeOrdersRepository(
      [order(2, status: WorkOrderStatus.tryParse(status)!)],
      detail: {
        ...orderDetailJson(number: 2, status: status),
        'allowedTransitions': <String>[],
        'customer': {
          'id': 'c1',
          'fullName': 'Juan Gómez',
          'phone': '+59899123456',
        },
      },
    ),
    permissions: permissions,
    role: 'RECEPTIONIST',
    estimates: FakeEstimatesRepository(estimates),
  );
  await app.pump(tester);
  await tester.tap(find.text('OT-000002'));
  await tester.pumpAndSettle();
  tester.view.physicalSize = const Size(1000, 8000);
  await tester.pumpAndSettle();
  if (permissions.contains('estimates.read')) {
    await tester.ensureVisible(find.widgetWithText(Tab, 'Presupuesto'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Presupuesto'));
    await tester.pumpAndSettle();
  }
  return app;
}

Finder field(String label) => find.widgetWithText(TextField, label);

/// Agrega una línea con la hoja: descripción, cantidad, precio y descuento.
Future<void> addLine(
  WidgetTester tester, {
  String description = 'Cambio de aceite',
  String quantity = '2',
  String price = '1000',
  String discount = '10',
}) async {
  await tester.tap(find.text('Agregar línea'));
  await tester.pumpAndSettle();
  await tester.enterText(field('Descripción'), description);
  await tester.enterText(field('Cantidad'), quantity);
  await tester.enterText(field('Precio sin IVA'), price);
  await tester.enterText(field('Descuento (%)'), discount);
  await tester.pump();
}

void main() {
  testWidgets(
    'sin estimates.read no hay pestaña de presupuesto (el mecánico hoy)',
    (tester) async {
      await openEstimates(tester, permissions: technicianPermissions);
      expect(find.widgetWithText(Tab, 'Presupuesto'), findsNothing);
    },
  );

  group('crear', () {
    testWidgets(
      'sin presupuestos: invita a crear y "En blanco" abre un borrador vacío',
      (tester) async {
        final app = await openEstimates(tester);
        expect(find.text('Todavía no hay presupuestos'), findsOneWidget);
        await tester.tap(find.text('Nuevo presupuesto'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('En blanco'));
        await tester.pumpAndSettle();
        expect(app.estimates.creates.single['fromItems'], isFalse);
        expect(
          app.estimates.creates.single['key'],
          matches(RegExp(r'^[0-9a-f]{32}$')),
        );
        expect(find.text('Borrador creado'), findsOneWidget);
        expect(
          find.text('Todavía no agregaste ninguna línea.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '"Con los trabajos de la orden" pide cargarlos desde la orden',
      (tester) async {
        final app = await openEstimates(tester);
        await tester.tap(find.text('Nuevo presupuesto'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Con los trabajos de la orden'));
        await tester.pumpAndSettle();
        expect(app.estimates.creates.single['fromItems'], isTrue);
        expect(find.text('Cambio de rótula'), findsOneWidget);
      },
    );

    testWidgets('orden cerrada: no se puede crear', (tester) async {
      await openEstimates(tester, status: 'DELIVERED');
      expect(
        find.text('La orden está cerrada: ya no se pueden crear presupuestos.'),
        findsOneWidget,
      );
      expect(find.text('Nuevo presupuesto'), findsNothing);
    });

    testWidgets('sin estimates.write no se ofrece crear', (tester) async {
      await openEstimates(
        tester,
        permissions: [...technicianPermissions, 'estimates.read'],
      );
      expect(find.text('Nuevo presupuesto'), findsNothing);
    });

    testWidgets(
      'si ya hay un borrador no se ofrece otro y se abre el existente',
      (tester) async {
        await openEstimates(
          tester,
          estimates: [estimateJson(id: 'e1', items: [])],
        );
        expect(find.text('Nuevo presupuesto'), findsNothing);
        expect(
          find.text('Todavía no agregaste ninguna línea.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '409 ESTIMATE_DRAFT_EXISTS: avisa y abre el borrador existente',
      (tester) async {
        final app = await openEstimates(tester);
        await tester.tap(find.text('Nuevo presupuesto'));
        await tester.pumpAndSettle();
        // Otra persona creó un borrador entre medio.
        app.estimates.estimates.add(
          estimateJson(id: 'e9', number: 9, items: []),
        );
        await tester.tap(find.text('En blanco'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Ya hay un borrador abierto'),
          findsOneWidget,
        );
        expect(
          find.text('Todavía no agregaste ninguna línea.'),
          findsOneWidget,
        );
      },
    );
  });

  group('editor', () {
    Future<TestApp> openDraft(
      WidgetTester tester, {
      List<Map<String, dynamic>>? items,
    }) => openEstimates(
      tester,
      estimates: [estimateJson(id: 'e1', items: items ?? [])],
    );

    testWidgets(
      'agregar una línea: total de la línea y totales en vivo (mismo cálculo que la API)',
      (tester) async {
        await openDraft(tester);
        await addLine(tester);
        // 2 × 1000 = 2000 − 10 % = 1800; IVA 22 % = 396; total 2196
        expect(find.text('Total de la línea: \$ 2.196,00'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Agregar línea'));
        await tester.pumpAndSettle();
        expect(find.text('Cambio de aceite'), findsOneWidget);
        expect(
          find.text('Mano de obra · 2 × \$ 1.000,00 · desc. 10 %'),
          findsOneWidget,
        );
        expect(find.text('Subtotal'), findsOneWidget);
        expect(find.text('\$ 1.800,00'), findsOneWidget);
        expect(find.text('\$ 396,00'), findsOneWidget);
        expect(find.text('\$ 2.196,00'), findsWidgets);
      },
    );

    testWidgets('una línea inválida no se agrega y marca el campo', (
      tester,
    ) async {
      await openDraft(tester);
      await tester.tap(find.text('Agregar línea'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar línea'));
      await tester.pump();
      expect(find.text('Escribí una descripción.'), findsOneWidget);
      expect(find.text('Precio inválido.'), findsOneWidget);
      expect(find.text('Todavía no agregaste ninguna línea.'), findsOneWidget);
    });

    testWidgets(
      'guardar: PUT con If-Match, números como números y descuento en fracción',
      (tester) async {
        final app = await openDraft(tester);
        await addLine(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Agregar línea'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Guardar borrador'));
        await tester.pumpAndSettle();

        final u = app.estimates.updates.single;
        expect(u['rowVersion'], 1);
        final body = u['body'] as Map<String, Object?>;
        expect(body['currency'], 'UYU');
        expect(body['validUntil'], isNull);
        expect(body['notes'], isNull);
        expect((body['items'] as List).single, {
          'kind': 'LABOR',
          'description': 'Cambio de aceite',
          'quantity': 2,
          'unitPrice': 1000,
          'discountPct': 0.1,
          'taxRate': 0.22,
          'optional': false,
        });
        expect(find.text('Borrador guardado'), findsOneWidget);
        expect(find.text('Sin cambios'), findsOneWidget);
      },
    );

    testWidgets('cambiar a dólares cambia los importes mostrados', (
      tester,
    ) async {
      await openDraft(tester, items: [estimateItemJson()]);
      expect(find.text('\$ 122,00'), findsWidgets);
      await tester.tap(find.text('Dólares (USD)'));
      await tester.pump();
      expect(find.text('US\$ 122,00'), findsWidgets);
    });

    testWidgets('quitar una línea', (tester) async {
      await openDraft(tester, items: [estimateItemJson()]);
      await tester.tap(find.byTooltip('Quitar la línea 1'));
      await tester.pump();
      expect(find.text('Todavía no agregaste ninguna línea.'), findsOneWidget);
    });

    testWidgets('no se puede enviar con cambios sin guardar ni sin líneas', (
      tester,
    ) async {
      await openDraft(tester);
      var send = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Enviar al cliente'),
      );
      expect(send.onPressed, isNull); // sin líneas
      await addLine(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar línea'));
      await tester.pumpAndSettle();
      expect(
        find.text('Guardá los cambios antes de enviar el presupuesto.'),
        findsOneWidget,
      );
      send = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Enviar al cliente'),
      );
      expect(send.onPressed, isNull); // con cambios sin guardar
    });

    testWidgets('enviar: confirma, congela y pasa a solo lectura', (
      tester,
    ) async {
      final app = await openDraft(tester, items: [estimateItemJson()]);
      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Enviar al cliente'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('el contenido queda congelado'),
        findsOneWidget,
      );
      await tester.tap(find.text('Sí, enviar'));
      await tester.pumpAndSettle();
      expect(app.estimates.calls, contains('send:e1:1'));
      expect(find.text('Presupuesto enviado'), findsOneWidget);
      expect(
        find.textContaining('Esperando la respuesta del cliente'),
        findsOneWidget,
      );
      expect(find.text('Guardar borrador'), findsNothing);
    });

    testWidgets('si la orden no cambió de estado, lo dice', (tester) async {
      final app = await openDraft(tester, items: [estimateItemJson()]);
      app.estimates.orderMoves = false;
      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Enviar al cliente'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, enviar'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'La orden no cambió de estado: La orden está en Recibida.',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      '412 al guardar: avisa, "Recargar" y se conservan los cambios del usuario',
      (tester) async {
        final app = await openDraft(tester, items: [estimateItemJson()]);
        await tester.enterText(field('Notas para el cliente'), 'Mis notas');
        await tester.pump();
        app.estimates.nextError = const ApiException(
          status: 412,
          code: 'PRECONDITION_FAILED',
        );
        // Otra persona cambió el presupuesto (versión nueva en el servidor).
        app.estimates.estimates.first['rowVersion'] = 5;
        await tester.tap(find.text('Guardar borrador'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('El presupuesto cambió mientras lo editabas'),
          findsOneWidget,
        );

        await tester.tap(find.text('Recargar'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TextField>(field('Notas para el cliente'))
              .controller!
              .text,
          'Mis notas',
        );
        await tester.tap(find.text('Guardar borrador'));
        await tester.pumpAndSettle();
        expect(app.estimates.updates.last['rowVersion'], 5);
        expect(find.text('Borrador guardado'), findsOneWidget);
      },
    );

    testWidgets('eliminar el borrador: confirma y vuelve al estado vacío', (
      tester,
    ) async {
      final app = await openDraft(tester);
      await tester.tap(find.text('Eliminar borrador'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No se puede deshacer'), findsOneWidget);
      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();
      expect(app.estimates.calls, contains('delete:e1:1'));
      expect(find.text('Borrador eliminado'), findsOneWidget);
      expect(find.text('Todavía no hay presupuestos'), findsOneWidget);
    });

    testWidgets('al salir con cambios sin guardar pide confirmar', (
      tester,
    ) async {
      await openDraft(tester, items: [estimateItemJson()]);
      await tester.enterText(field('Notas para el cliente'), 'algo');
      await tester.pump();
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Cambios sin guardar'), findsOneWidget);
    });
  });

  group('solo lectura y respuesta del cliente', () {
    List<Map<String, dynamic>> sent() => [
      estimateJson(
        id: 'e1',
        status: 'SENT',
        sentAt: '2026-12-05T16:00:00.000Z',
        validUntil: '2026-12-31T02:59:59.000Z',
        contentHash:
            'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90',
        notes: 'Gracias por confiar',
        items: [estimateItemJson(discountPct: 0.1, lineTotal: 122)],
      ),
    ];

    testWidgets('detalle: líneas, totales, vigencia, notas y huella', (
      tester,
    ) async {
      await openEstimates(tester, estimates: sent());
      expect(find.text('PRE-000004'), findsOneWidget);
      expect(find.text('Enviado'), findsWidgets);
      expect(
        find.textContaining(
          'Versión 1 · Enviado el 05/12/2026 · Válido hasta el 30/12/2026',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Huella: a1b2c3d4…'), findsOneWidget);
      expect(find.text('Cambio de aceite'), findsOneWidget);
      expect(find.textContaining('IVA 22 %'), findsOneWidget);
      expect(find.text('Gracias por confiar'), findsOneWidget);
      expect(find.text('Guardar borrador'), findsNothing);
    });

    testWidgets(
      'registrar que el cliente aprobó: valida, registra y muestra la decisión',
      (tester) async {
        final app = await openEstimates(tester, estimates: sent());
        await tester.tap(find.text('Registrar respuesta del cliente'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TextField>(field('Nombre de quien respondió'))
              .controller!
              .text,
          'Juan Gómez',
        );
        await tester.tap(find.text('Registrar'));
        await tester.pump();
        expect(find.text('Elegí si aprobó o rechazó.'), findsOneWidget);
        expect(app.estimates.decisions, isEmpty);

        await tester.tap(find.text('Aprobó'));
        await tester.pump();
        await tester.tap(find.text('Por teléfono'));
        await tester.pump();
        await tester.tap(find.text('Registrar'));
        await tester.pumpAndSettle();

        final d = app.estimates.decisions.single;
        expect(d['approved'], isTrue);
        expect(d['channel'], 'PHONE');
        expect(d['name'], 'Juan Gómez');
        expect(d['key'], matches(RegExp(r'^[0-9a-f]{32}$')));
        expect(
          find.textContaining('Los trabajos aprobados ya figuran en la orden'),
          findsWidgets,
        );
        expect(
          find.text('Aprobado por Juan Gómez el 05/12/2026 14:00'),
          findsOneWidget,
        );
        expect(find.text('Canal: Por teléfono'), findsOneWidget);
        expect(find.text('Registrar respuesta del cliente'), findsNothing);
      },
    );

    testWidgets('rechazo con motivo', (tester) async {
      final app = await openEstimates(tester, estimates: sent());
      await tester.tap(find.text('Registrar respuesta del cliente'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rechazó'));
      await tester.pump();
      await tester.enterText(field('Motivo'), 'Muy caro');
      await tester.tap(find.text('Registrar'));
      await tester.pumpAndSettle();
      expect(app.estimates.decisions.single['approved'], isFalse);
      expect(app.estimates.decisions.single['reason'], 'Muy caro');
      expect(find.text('Motivo: Muy caro'), findsOneWidget);
      expect(
        find.text('Rechazado por Juan Gómez el 05/12/2026 14:00'),
        findsOneWidget,
      );
    });

    testWidgets('error del servidor al registrar: mensaje claro', (
      tester,
    ) async {
      final app = await openEstimates(tester, estimates: sent());
      app.estimates.nextError = const ApiException(
        status: 409,
        code: 'ESTIMATE_NOT_PENDING',
      );
      await tester.tap(find.text('Registrar respuesta del cliente'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aprobó'));
      await tester.pump();
      await tester.tap(find.text('Registrar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Este presupuesto ya no está esperando respuesta.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'orden cerrada o sin estimates.decide: no se ofrece registrar la respuesta',
      (tester) async {
        await openEstimates(tester, estimates: sent(), status: 'DELIVERED');
        expect(find.text('Registrar respuesta del cliente'), findsNothing);
      },
    );

    testWidgets('sin estimates.decide no se ofrece', (tester) async {
      await openEstimates(
        tester,
        estimates: sent(),
        permissions: [
          ...technicianPermissions,
          'estimates.read',
          'estimates.write',
        ],
      );
      expect(find.text('Registrar respuesta del cliente'), findsNothing);
    });

    testWidgets('PDF: ver y compartir con el nombre del panel web', (
      tester,
    ) async {
      final app = await openEstimates(tester, estimates: sent());
      await tester.tap(find.text('Ver PDF'));
      await tester.pumpAndSettle();
      expect(app.documents.estimateCalls, ['e1']);
      expect(app.launcher.opened.single, '/tmp/pdf/PRE-000004-v1.pdf');
      await tester.tap(find.text('Compartir PDF'));
      await tester.pumpAndSettle();
      expect(
        app.launcher.sharedFiles.single.subject,
        'Presupuesto PRE-000004 (versión 1)',
      );
    });
  });

  group('versiones', () {
    testWidgets(
      'abre el borrador por defecto; se puede ver una versión anterior (reemplazada)',
      (tester) async {
        await openEstimates(
          tester,
          estimates: [
            estimateJson(
              id: 'e1',
              version: 1,
              status: 'SUPERSEDED',
              sentAt: '2026-12-01T16:00:00.000Z',
            ),
            estimateJson(
              id: 'e2',
              version: 2,
              number: 5,
              items: [estimateItemJson()],
            ),
          ],
        );
        expect(
          find.text('Eliminar borrador'),
          findsOneWidget,
        ); // el borrador (v2)
        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('PRE-000004 · v1').last);
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Este presupuesto fue reemplazado por una versión más nueva.',
          ),
          findsOneWidget,
        );
        expect(find.text('Eliminar borrador'), findsNothing);
      },
    );

    testWidgets('copiar la versión mostrada crea un borrador nuevo', (
      tester,
    ) async {
      final app = await openEstimates(
        tester,
        estimates: [
          estimateJson(
            id: 'e1',
            version: 1,
            status: 'EXPIRED',
            sentAt: '2026-12-01T16:00:00.000Z',
          ),
        ],
      );
      expect(
        find.textContaining('Este presupuesto venció sin respuesta'),
        findsOneWidget,
      );
      await tester.tap(find.text('Nuevo presupuesto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copiar la versión 1'));
      await tester.pumpAndSettle();
      expect(app.estimates.creates.single['copy'], 'e1');
      expect(find.text('Eliminar borrador'), findsOneWidget);
    });
  });
}
