import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/notifications/domain/logic/notification_text.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_fixtures.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';
import '../../support/search_notification_fakes.dart';

import 'package:gestiontm_mobile/features/notifications/data/mappers/notification_mappers.dart';
import 'package:gestiontm_mobile/features/notifications/domain/entities/notification_entities.dart';

AppNotification n(String template, [Map<String, Object?> payload = const {}]) =>
    appNotificationFromJson(notificationJson('x', template, payload: payload));

void main() {
  group('texto de cada aviso', () {
    test('orden asignada, con y sin quién la asignó', () {
      final v = describeNotification(
        n('work-order-assigned', {
          'workOrderId': 'o1',
          'workOrderNumber': 'OT-000123',
          'plate': 'SBD1357',
          'assignedByName': 'Marta',
        }),
      );
      expect(v.title, 'Te asignaron una orden');
      expect(v.description, 'OT-000123 · SBD1357, asignada por Marta.');
      expect(v.orderId, 'o1');
      final anon = describeNotification(
        n('work-order-assigned', {
          'workOrderId': 'o1',
          'workOrderNumber': 'OT-000123',
          'plate': 'SBD1357',
        }),
      );
      expect(anon.description, 'OT-000123 · SBD1357.');
    });

    test('cambio de estado traduce los estados', () {
      final v = describeNotification(
        n('work-order-status-changed', {
          'workOrderId': 'o1',
          'workOrderNumber': 'OT-000007',
          'plate': 'ABC123',
          'from': 'IN_REPAIR',
          'to': 'READY_FOR_PICKUP',
          'changedByName': 'Ana',
        }),
      );
      expect(v.title, 'Cambió el estado de una orden');
      expect(
        v.description,
        'OT-000007 · ABC123: de En reparación a Lista para retirar, por Ana.',
      );
    });

    test('orden nueva, desasignada y presupuesto decidido', () {
      expect(
        describeNotification(
          n('work-order-created', {
            'workOrderNumber': 'OT-000009',
            'plate': 'XYZ',
            'createdByName': 'Luis',
          }),
        ).description,
        'OT-000009 · XYZ, creada por Luis.',
      );
      expect(
        describeNotification(
          n('work-order-unassigned', {
            'workOrderNumber': 'OT-000009',
            'plate': 'XYZ',
            'assignedByName': 'Luis',
          }),
        ).description,
        'OT-000009 · XYZ: la reasignó Luis.',
      );
      final a = describeNotification(
        n('estimate-approved', {
          'estimateNumber': 'PRE-000004',
          'estimateVersion': 2,
          'workOrderNumber': 'OT-000009',
          'decidedByName': 'Juan',
          'channel': 'OWNER_PORTAL',
          'workOrderId': 'o9',
        }),
      );
      expect(a.title, 'Presupuesto aprobado');
      expect(
        a.description,
        'PRE-000004 (versión 2) de la orden OT-000009: aprobado por Juan, desde el portal.',
      );
      expect(a.orderId, 'o9');
      expect(
        describeNotification(n('estimate-rejected', {'channel': 'PHONE'}))
            .title,
        'Presupuesto rechazado',
      );
    });

    test('mantenimiento y plantilla desconocida no rompen', () {
      final m = describeNotification(
        n('maintenance-due', {
          'kind': 'Cambio de aceite',
          'plate': 'ABC123',
          'reminder': true,
        }),
      );
      expect(m.title, 'Recordatorio de mantenimiento');
      expect(m.description, 'Cambio de aceite · ABC123');
      expect(m.orderId, isNull);
      final g = describeNotification(n('algo-nuevo'));
      expect(g.title, 'Tenés una notificación nueva');
    });
  });

  group('bandeja', () {
    Future<TestApp> openAvisos(
      WidgetTester tester, {
      List<Map<String, dynamic>>? items,
      void Function(FakeNotificationsRepository)? configure,
    }) async {
      final repo = FakeNotificationsRepository(
        items ??
            [
              notificationJson(
                'n1',
                'work-order-assigned',
                payload: {
                  'workOrderId': 'order-2',
                  'workOrderNumber': 'OT-000002',
                  'plate': 'SBD1357',
                },
              ),
              notificationJson(
                'n2',
                'work-order-status-changed',
                read: true,
                payload: {
                  'workOrderId': 'order-2',
                  'workOrderNumber': 'OT-000002',
                  'plate': 'SBD1357',
                  'from': 'RECEIVED',
                  'to': 'DIAGNOSING',
                },
              ),
              notificationJson(
                'n3',
                'maintenance-due',
                payload: {'kind': 'Aceite', 'plate': 'ABC123'},
              ),
            ],
      );
      configure?.call(repo);
      final app = TestApp(
        api: FakeAuthRepository()..onRefresh = (_) async => grant(),
        store: InMemoryRefreshTokenStore('rt'),
        repo: FakeOrdersRepository([
          order(2, status: WorkOrderStatus.inRepair),
        ]),
        notifications: repo,
      );
      await app.pump(tester);
      await tester.tap(find.text('Avisos'));
      await tester.pumpAndSettle();
      return app;
    }

    testWidgets(
      'la barra muestra la insignia de no leídas y la bandeja las destaca',
      (tester) async {
        final app = await openAvisos(tester);
        expect(find.text('2'), findsOneWidget); // insignia: n1 y n3 sin leer
        expect(find.text('Te asignaron una orden'), findsOneWidget);
        expect(find.text('Cambió el estado de una orden'), findsOneWidget);
        expect(find.text('Mantenimiento por vencer'), findsOneWidget);
        expect(app.notifications.calls, contains('list:all:-:25'));
      },
    );

    testWidgets(
      'tocar un aviso lo marca leído, baja la insignia y abre la orden',
      (tester) async {
        final app = await openAvisos(tester);
        await tester.tap(find.text('Te asignaron una orden'));
        await tester.pumpAndSettle();
        expect(app.notifications.calls, contains('read:n1'));
        expect(
          find.widgetWithText(Tab, 'Historial'),
          findsOneWidget,
        ); // abrió el detalle de la orden
      },
    );

    testWidgets(
      'un aviso sin orden (mantenimiento) se marca leído y no navega',
      (tester) async {
        final app = await openAvisos(tester);
        await tester.tap(find.text('Mantenimiento por vencer'));
        await tester.pumpAndSettle();
        expect(app.notifications.calls, contains('read:n3'));
        expect(find.text('Avisos'), findsWidgets);
        expect(find.text('1'), findsOneWidget); // quedó solo n1 sin leer
      },
    );

    testWidgets('"Marcar todas" y filtro de no leídas', (tester) async {
      final app = await openAvisos(tester);
      await tester.tap(find.text('No leídas'));
      await tester.pumpAndSettle();
      expect(app.notifications.calls.last, 'list:unread:-:25');
      expect(find.text('Cambió el estado de una orden'), findsNothing);
      await tester.tap(find.text('Marcar todas'));
      await tester.pumpAndSettle();
      expect(app.notifications.calls, contains('readAll'));
      expect(
        find.text('Todas las notificaciones quedaron como leídas'),
        findsOneWidget,
      );
      expect(find.text('Estás al día'), findsOneWidget);
      expect(app.notifications.unread, 0);
    });

    testWidgets('sin avisos: estado vacío', (tester) async {
      await openAvisos(tester, items: []);
      expect(find.text('No tenés notificaciones'), findsOneWidget);
    });

    testWidgets('error al cargar: mensaje y reintento', (tester) async {
      final app = await openAvisos(
        tester,
        configure: (r) => r.error = const ApiException.network(),
      );
      expect(
        find.text('No pudimos cargar las notificaciones.'),
        findsOneWidget,
      );
      app.notifications.error = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Te asignaron una orden'), findsOneWidget);
    });

    testWidgets('si falla marcar como leída, se revierte', (tester) async {
      final app = await openAvisos(tester);
      app.notifications.markError = const ApiException.network();
      await tester.tap(find.text('Mantenimiento por vencer'));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget); // la insignia vuelve a 2
    });

    testWidgets('carga más al llegar al final', (tester) async {
      final many = [
        for (var i = 0; i < 30; i++)
          notificationJson(
            'n$i',
            'maintenance-due',
            payload: {'kind': 'Aceite $i', 'plate': 'P$i'},
          ),
      ];
      final app = await openAvisos(tester, items: many);
      await tester.drag(find.byType(ListView).first, const Offset(0, -5000));
      await tester.pumpAndSettle();
      expect(
        app.notifications.calls.any((c) => c.startsWith('list:all:25')),
        isTrue,
      );
      expect(find.text('Mantenimiento por vencer'), findsWidgets);
    });
  });
}
