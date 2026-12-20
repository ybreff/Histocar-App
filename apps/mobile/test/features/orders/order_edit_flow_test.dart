import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_fixtures.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';

/// Abre el detalle de una orden en el estado indicado, con los permisos indicados.
Future<({TestApp app, FakeOrdersRepository repo})> openDetail(
  WidgetTester tester, {
  String status = 'DIAGNOSING',
  List<String>? allowed,
  List<String> permissions = technicianPermissions,
  String role = 'TECHNICIAN',
}) async {
  final listed = order(2, status: WorkOrderStatus.tryParse(status)!);
  final repo = FakeOrdersRepository(
    [listed],
    detail: {
      ...orderDetailJson(number: 2, status: status),
      'allowedTransitions': ?allowed,
      'items': [
        {
          'id': 'i1',
          'kind': 'LABOR',
          'description': 'Cambio de rótula',
          'quantity': 1.5,
          'done': true,
          'sortOrder': 0,
        },
      ],
    },
  );
  final app = TestApp(
    api: FakeAuthRepository()..onRefresh = (_) async => grant(),
    store: InMemoryRefreshTokenStore('rt'),
    repo: repo,
    permissions: permissions,
    role: role,
  );
  await app.pump(tester);
  await tester.tap(find.text('OT-000002'));
  await tester.pumpAndSettle();
  return (app: app, repo: repo);
}

const diagnosingAllowed = ['AWAITING_APPROVAL', 'IN_REPAIR', 'CANCELLED'];

void main() {
  group('cambio de estado', () {
    testWidgets(
      'botón principal: siguiente estado sugerido, con notas y If-Match',
      (tester) async {
        final t = await openDetail(tester, allowed: diagnosingAllowed);
        expect(find.text('Pasar a En reparación'), findsOneWidget);

        await tester.tap(find.text('Pasar a En reparación'));
        await tester.pumpAndSettle();
        expect(find.text('Estado actual: En diagnóstico'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Nota interna (opcional)'),
          '  Se aprobó  ',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Nota para el cliente (opcional)'),
          'Empezamos hoy',
        );
        await tester.tap(find.text('Confirmar'));
        await tester.pumpAndSettle();

        final w = t.repo.writes.single;
        expect(w['op'], 'status');
        expect(w['to'], WorkOrderStatus.inRepair);
        expect(w['version'], 3);
        expect(
          w['note'],
          '  Se aprobó  ',
        ); // el repositorio recorta; la pantalla envía lo escrito
        expect(w['publicNote'], 'Empezamos hoy');
        expect(w['override'], false);
        // La hoja se cerró y la cabecera refleja el estado nuevo.
        expect(find.text('Confirmar'), findsNothing);
        expect(find.text('En reparación'), findsWidgets);
        // Y la lista se volvió a pedir.
        expect(t.repo.calls.length, greaterThan(1));
      },
    );

    testWidgets(
      'menú "Más": cancelar la orden usa confirmación destructiva y deja la orden cerrada',
      (tester) async {
        final t = await openDetail(tester, allowed: diagnosingAllowed);
        await tester.tap(find.byTooltip('Más cambios de estado'));
        await tester.pumpAndSettle();
        // Cancelar va al final de la lista.
        expect(find.text('Pasar a Esperando aprobación'), findsOneWidget);
        await tester.tap(find.text('Cancelar orden'));
        await tester.pumpAndSettle();
        expect(find.text('Cancelar la orden'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Cancelar orden'));
        await tester.pumpAndSettle();

        expect(t.repo.writes.single['to'], WorkOrderStatus.cancelled);
        expect(
          find.text('Esta orden fue cancelada y no se puede modificar.'),
          findsOneWidget,
        );
        expect(find.textContaining('Pasar a'), findsNothing);
      },
    );

    testWidgets(
      '412: avisa, "Recargar" trae la versión nueva y cierra la hoja',
      (tester) async {
        final t = await openDetail(tester, allowed: diagnosingAllowed);
        await tester.tap(find.text('Pasar a En reparación'));
        await tester.pumpAndSettle();
        t.repo.nextWriteError = const ApiException(
          status: 412,
          code: 'PRECONDITION_FAILED',
        );
        // Otra persona ya la cambió.
        t.repo.live = {
          ...t.repo.live,
          'status': 'WAITING_PARTS',
          'version': 9,
          'allowedTransitions': ['IN_REPAIR'],
        };
        await tester.tap(find.text('Confirmar'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('La orden cambió mientras la editabas'),
          findsOneWidget,
        );

        await tester.tap(find.text('Recargar'));
        await tester.pumpAndSettle();
        expect(find.text('Confirmar'), findsNothing);
        expect(find.text('Esperando repuestos'), findsWidgets);
        expect(
          find.text('Pasar a En reparación'),
          findsOneWidget,
        ); // ahora la acción es otra
      },
    );

    testWidgets(
      '422 APPROVAL_REQUIRED sin permiso de override: pide a recepción, sin botón',
      (tester) async {
        final t = await openDetail(
          tester,
          status: 'AWAITING_APPROVAL',
          allowed: ['IN_REPAIR', 'DIAGNOSING', 'CANCELLED'],
        );
        await tester.tap(find.text('Pasar a En reparación'));
        await tester.pumpAndSettle();
        t.repo.nextWriteError = const ApiException(
          status: 422,
          code: 'APPROVAL_REQUIRED',
        );
        await tester.tap(find.text('Confirmar'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Pedile a recepción'), findsOneWidget);
        expect(find.text('Registrar aprobación presencial'), findsNothing);
        // La hoja sigue abierta para elegir otra acción.
        expect(find.text('Confirmar'), findsOneWidget);
      },
    );

    testWidgets(
      '422 APPROVAL_REQUIRED con permiso: registra la aprobación presencial (override)',
      (tester) async {
        final t = await openDetail(
          tester,
          status: 'AWAITING_APPROVAL',
          allowed: ['IN_REPAIR', 'DIAGNOSING', 'CANCELLED'],
          role: 'RECEPTIONIST',
          permissions: [
            ...technicianPermissions,
            'work_orders.approval_override',
          ],
        );
        await tester.tap(find.text('Pasar a En reparación'));
        await tester.pumpAndSettle();
        t.repo.nextWriteError = const ApiException(
          status: 422,
          code: 'APPROVAL_REQUIRED',
        );
        await tester.tap(find.text('Confirmar'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Registrar aprobación presencial'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('¿El cliente aprobó el trabajo en persona?'),
          findsOneWidget,
        );
        await tester.tap(find.text('Sí, aprobó'));
        await tester.pumpAndSettle();

        expect(t.repo.writes, hasLength(2));
        expect(t.repo.writes.first['override'], false);
        expect(t.repo.writes.last['override'], true);
        expect(find.text('Confirmar'), findsNothing);
      },
    );

    testWidgets(
      'sin red: error recuperable y se puede reintentar sin duplicar',
      (tester) async {
        final t = await openDetail(tester, allowed: diagnosingAllowed);
        await tester.tap(find.text('Pasar a En reparación'));
        await tester.pumpAndSettle();
        t.repo.nextWriteError = const ApiException.network();
        await tester.tap(find.text('Confirmar'));
        await tester.pumpAndSettle();
        expect(find.textContaining('No pudimos conectarnos'), findsOneWidget);

        await tester.tap(find.text('Confirmar'));
        await tester.pumpAndSettle();
        expect(t.repo.writes, hasLength(2));
        expect(t.repo.writes.every((w) => w['version'] == 3), isTrue);
        expect(find.text('Confirmar'), findsNothing);
      },
    );

    testWidgets('sin permiso change_status no hay acciones de estado', (
      tester,
    ) async {
      await openDetail(
        tester,
        allowed: diagnosingAllowed,
        permissions: ['work_orders.read'],
      );
      expect(find.textContaining('Pasar a'), findsNothing);
    });

    testWidgets(
      'orden entregada: cerrada, sin acciones ni formularios de edición',
      (tester) async {
        await openDetail(tester, status: 'DELIVERED', allowed: []);
        expect(
          find.text('Esta orden ya fue entregada y no se puede modificar.'),
          findsOneWidget,
        );
        expect(find.textContaining('Pasar a'), findsNothing);
        expect(find.text('Guardar cambios'), findsNothing);
        expect(find.text('Sin cambios'), findsNothing);
      },
    );
  });

  group('resumen', () {
    testWidgets('guarda solo lo cambiado, con la versión vigente', (
      tester,
    ) async {
      final t = await openDetail(tester, allowed: diagnosingAllowed);
      expect(find.text('Sin cambios'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Diagnóstico (interno)'),
        '  Rótula y bujes  ',
      );
      await tester.pump();
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      final w = t.repo.writes.single;
      expect(w['op'], 'update');
      expect(w['version'], 3);
      expect(w['fields'], {'diagnosis': 'Rótula y bujes'});
      expect(find.text('Cambios guardados.'), findsOneWidget);
      expect(find.text('Sin cambios'), findsOneWidget);
    });

    testWidgets('vaciar un campo lo borra (null) y "Descartar" restaura', (
      tester,
    ) async {
      final t = await openDetail(tester, allowed: diagnosingAllowed);
      await tester.enterText(
        find.widgetWithText(TextField, 'Diagnóstico (interno)'),
        '',
      );
      await tester.pump();
      await tester.tap(find.text('Descartar cambios'));
      await tester.pump();
      expect(find.text('Sin cambios'), findsOneWidget);
      expect(t.repo.writes, isEmpty);

      await tester.enterText(
        find.widgetWithText(TextField, 'Diagnóstico (interno)'),
        '',
      );
      await tester.pump();
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(
        (t.repo.writes.single['fields'] as Map).containsKey('diagnosis'),
        isTrue,
      );
      expect((t.repo.writes.single['fields'] as Map)['diagnosis'], isNull);
    });

    testWidgets(
      '412: "Recargar" trae lo nuevo y conserva lo que el usuario escribió',
      (tester) async {
        final t = await openDetail(tester, allowed: diagnosingAllowed);
        await tester.enterText(
          find.widgetWithText(TextField, 'Diagnóstico (interno)'),
          'Mi diagnóstico',
        );
        await tester.pump();
        t.repo.nextWriteError = const ApiException(
          status: 412,
          code: 'PRECONDITION_FAILED',
        );
        t.repo.live = {
          ...t.repo.live,
          'publicNote': 'Nota de otra persona',
          'version': 9,
        };
        await tester.tap(find.text('Guardar cambios'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('La orden cambió mientras la editabas'),
          findsOneWidget,
        );

        await tester.tap(find.text('Recargar'));
        await tester.pumpAndSettle();
        expect(
          find.text('Nota de otra persona'),
          findsOneWidget,
        ); // campo sin tocar: lo nuevo
        expect(
          find.text('Mi diagnóstico'),
          findsOneWidget,
        ); // campo editado: se conserva

        await tester.tap(find.text('Guardar cambios'));
        await tester.pumpAndSettle();
        expect(t.repo.writes.last['version'], 9);
        expect(t.repo.writes.last['fields'], {'diagnosis': 'Mi diagnóstico'});
      },
    );

    testWidgets('límite de longitud: no deja guardar', (tester) async {
      final t = await openDetail(tester, allowed: diagnosingAllowed);
      await tester.enterText(
        find.widgetWithText(TextField, 'Nota para el cliente'),
        'a' * 2001,
      );
      await tester.pump();
      expect(find.text('Máximo 2000 caracteres.'), findsOneWidget);
      // Pantalla alta: que el botón quede dentro del viewport sin desplazar.
      tester.view.physicalSize = const Size(3200, 6000);
      await tester.pumpAndSettle();
      final save = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Guardar cambios'),
      );
      expect(save.onPressed, isNull);
      expect(t.repo.writes, isEmpty);
    });

    testWidgets('sin permiso work_orders.update: solo lectura', (tester) async {
      await openDetail(
        tester,
        allowed: diagnosingAllowed,
        permissions: ['work_orders.read'],
      );
      expect(find.text('Sin cambios'), findsNothing);
      expect(find.text('Ruido en el tren delantero'), findsOneWidget);
    });

    testWidgets('fecha prometida: atajo "Mañana 18:00" y quitar', (
      tester,
    ) async {
      final t = await openDetail(tester, allowed: diagnosingAllowed);
      await tester.scrollUntilVisible(
        find.text('Mañana 18:00'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Mañana 18:00'));
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Guardar cambios'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      final iso =
          (t.repo.writes.single['fields'] as Map)['promisedAt'] as String;
      expect(
        DateTime.parse(iso).toUtc().hour,
        21,
      ); // 18:00 en Montevideo = 21:00Z
      expect(DateTime.parse(iso).isAfter(DateTime.now().toUtc()), isTrue);
    });
  });

  group('ítems', () {
    Future<void> goToItems(WidgetTester tester) async {
      await tester.tap(find.text('Ítems'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'agregar un trabajo y guardar: reemplazo total conservando ids',
      (tester) async {
        final t = await openDetail(tester, allowed: diagnosingAllowed);
        await goToItems(tester);
        expect(find.text('Sin cambios'), findsOneWidget);

        await tester.tap(find.text('Agregar trabajo'));
        await tester.pump();
        await tester.enterText(
          find.widgetWithText(TextField, 'Descripción').last,
          'Alineación',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Cantidad').last,
          '2,5',
        );
        await tester.pump();
        await tester.scrollUntilVisible(
          find.text('Guardar trabajos'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Guardar trabajos'));
        await tester.pumpAndSettle();

        final w = t.repo.writes.single;
        expect(w['op'], 'items');
        expect(w['version'], 3);
        final items = w['items'] as List<Map<String, Object?>>;
        expect(items, hasLength(2));
        expect(items[0]['id'], 'i1');
        expect(items[0]['quantity'], 1.5);
        expect(items[1], {
          'kind': 'LABOR',
          'description': 'Alineación',
          'quantity': 2.5,
          'done': false,
        });
        expect(find.text('Trabajos guardados.'), findsOneWidget);
      },
    );

    testWidgets(
      'descripción vacía o cantidad inválida: muestra errores y no envía',
      (tester) async {
        final t = await openDetail(tester, allowed: diagnosingAllowed);
        await goToItems(tester);
        await tester.tap(find.text('Agregar trabajo'));
        await tester.pump();
        await tester.enterText(
          find.widgetWithText(TextField, 'Cantidad').last,
          '0',
        );
        await tester.pump();
        await tester.scrollUntilVisible(
          find.text('Guardar trabajos'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Guardar trabajos'));
        await tester.pumpAndSettle();
        expect(find.text('Escribí la descripción.'), findsOneWidget);
        expect(find.text('Inválida'), findsOneWidget);
        expect(t.repo.writes, isEmpty);
      },
    );

    testWidgets('quitar un trabajo existente lo elimina del envío', (
      tester,
    ) async {
      final t = await openDetail(tester, allowed: diagnosingAllowed);
      await goToItems(tester);
      await tester.tap(find.byTooltip('Quitar trabajo'));
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Guardar trabajos'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Guardar trabajos'));
      await tester.pumpAndSettle();
      expect(t.repo.writes.single['items'], isEmpty);
    });

    testWidgets(
      '412: "Recargar" descarta lo editado y muestra los trabajos actuales',
      (tester) async {
        final t = await openDetail(tester, allowed: diagnosingAllowed);
        await goToItems(tester);
        await tester.tap(find.text('Agregar trabajo'));
        await tester.pump();
        await tester.enterText(
          find.widgetWithText(TextField, 'Descripción').last,
          'Mío',
        );
        await tester.pump();
        t.repo.nextWriteError = const ApiException(
          status: 412,
          code: 'PRECONDITION_FAILED',
        );
        t.repo.live = {
          ...t.repo.live,
          'version': 9,
          'items': [
            {
              'id': 'i7',
              'kind': 'PART',
              'description': 'De otra persona',
              'quantity': 1,
              'done': false,
              'sortOrder': 0,
            },
          ],
        };
        await tester.scrollUntilVisible(
          find.text('Guardar trabajos'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Guardar trabajos'));
        await tester.pumpAndSettle();
        expect(find.textContaining('se descartan tus cambios'), findsOneWidget);

        await tester.tap(find.text('Recargar'));
        await tester.pumpAndSettle();
        expect(find.text('De otra persona'), findsOneWidget);
        expect(find.text('Mío'), findsNothing);
        expect(find.text('Sin cambios'), findsOneWidget);
      },
    );

    testWidgets('orden cerrada: lista de solo lectura', (tester) async {
      await openDetail(tester, status: 'CANCELLED', allowed: []);
      await goToItems(tester);
      expect(find.text('Cambio de rótula'), findsOneWidget);
      expect(find.text('Agregar trabajo'), findsNothing);
    });
  });

  group('cambios sin guardar', () {
    testWidgets(
      'al volver con ediciones pide confirmar; "Seguir editando" se queda',
      (tester) async {
        final t = await openDetail(tester, allowed: diagnosingAllowed);
        await tester.enterText(
          find.widgetWithText(TextField, 'Diagnóstico (interno)'),
          'Algo',
        );
        await tester.pump();

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Cambios sin guardar'), findsOneWidget);
        await tester.tap(find.text('Seguir editando'));
        await tester.pumpAndSettle();
        expect(
          find.text('Algo'),
          findsOneWidget,
        ); // sigue en el detalle con lo escrito

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Descartar y salir'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Órdenes'),
          ),
          findsOneWidget,
        ); // volvió a la lista
        expect(t.repo.writes, isEmpty);
      },
    );

    testWidgets('sin ediciones vuelve directo', (tester) async {
      await openDetail(tester, allowed: diagnosingAllowed);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Cambios sin guardar'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Órdenes'),
        ),
        findsOneWidget,
      );
    });
  });
}
