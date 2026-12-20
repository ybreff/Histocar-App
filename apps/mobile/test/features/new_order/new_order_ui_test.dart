import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/customers/domain/entities/customer_entities.dart';
import 'package:gestiontm_mobile/features/orders/domain/entities/order_entities.dart'
    show OrderSummary;
import 'package:gestiontm_mobile/features/vehicles/domain/entities/vehicle_entities.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_fixtures.dart';
import '../../support/customer_vehicle_fakes.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';

const creator = [
  ...technicianPermissions,
  'work_orders.create',
  'reception.write',
];

const hilux = Vehicle(
  id: 'veh-9',
  customerId: 'cust-9',
  ownerName: 'Ana Pérez',
  plate: 'SBD1357',
  brand: 'Toyota',
  model: 'Hilux',
  year: 2018,
);

Finder field(String label) => find.widgetWithText(TextField, label);

Future<TestApp> openNewOrder(
  WidgetTester tester, {
  List<String> permissions = creator,
  String role = 'RECEPTIONIST',
  List<Vehicle> vehicles = const [hilux],
  List<Customer>? customers,
  FakeMembersRepository? members,
  List<OrderSummary> existingOrders = const [],
}) async {
  final repo = FakeOrdersRepository([for (final o in existingOrders) o]);
  final app = TestApp(
    api: FakeAuthRepository()..onRefresh = (_) async => grant(),
    store: InMemoryRefreshTokenStore('rt'),
    repo: repo,
    permissions: permissions,
    role: role,
    vehicles: FakeVehiclesRepository([...vehicles]),
    customers: FakeCustomersRepository(
      customers ??
          [
            const Customer(
              id: 'cust-L',
              fullName: 'Lucía Fernández',
              phone: '+59899111222',
            ),
          ],
    ),
    members: members,
  );
  await app.pump(tester);
  tester.view.physicalSize = const Size(1000, 8000);
  await tester.pumpAndSettle();
  if (permissions.contains('work_orders.create')) {
    await tester.tap(find.byTooltip('Nueva orden'));
    await tester.pumpAndSettle();
  }
  return app;
}

/// Escribe la matrícula y espera la búsqueda (250 ms de espera).
Future<void> typePlate(WidgetTester tester, String plate) async {
  await tester.enterText(field('Patente'), plate);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('el botón "Nueva orden" solo aparece con work_orders.create', (
    tester,
  ) async {
    await openNewOrder(
      tester,
      permissions: technicianPermissions,
      role: 'TECHNICIAN',
    );
    expect(find.byTooltip('Nueva orden'), findsNothing);
  });

  group('búsqueda del vehículo', () {
    testWidgets('normaliza la matrícula al escribir y busca tras 250 ms', (
      tester,
    ) async {
      final app = await openNewOrder(tester);
      await tester.enterText(field('Patente'), 'sbd-13 57');
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.widget<TextField>(field('Patente')).controller!.text,
        'SBD1357',
      );
      expect(app.vehicles.lookups, isEmpty); // todavía en espera
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(app.vehicles.lookups, ['SBD1357']);
    });

    testWidgets('matrícula inválida no busca', (tester) async {
      final app = await openNewOrder(tester);
      await typePlate(tester, 'AB');
      expect(app.vehicles.lookups, isEmpty);
    });

    testWidgets(
      'vehículo encontrado: ficha, dueño, último km y aviso de orden abierta',
      (tester) async {
        final app = await openNewOrder(
          tester,
          customers: [
            const Customer(
              id: 'cust-9',
              fullName: 'Ana Pérez',
              phone: '+59899123456',
            ),
          ],
          existingOrders: [
            orderForVehicle(7, 'veh-9', status: WorkOrderStatus.inRepair),
          ],
        );
        app.vehicles.mileage['veh-9'] = 123456;
        await typePlate(tester, 'SBD1357');
        expect(find.text('Vehículo encontrado'), findsOneWidget);
        expect(find.text('SBD1357 · Toyota Hilux 2018'), findsOneWidget);
        expect(find.text('Dueño: Ana Pérez'), findsOneWidget);
        expect(
          find.text('Último kilometraje registrado: 123.456 km'),
          findsOneWidget,
        );
        expect(find.byTooltip('WhatsApp'), findsOneWidget);
        expect(
          find.textContaining('ya tiene una orden abierta'),
          findsOneWidget,
        );
        expect(
          find.textContaining('OT-000007 está en estado En reparación'),
          findsOneWidget,
        );
        // No se pide cliente ni datos del vehículo.
        expect(find.text('Cliente existente'), findsNothing);
        expect(find.text('Marca'), findsNothing);
      },
    );

    testWidgets('error de búsqueda: aviso con reintento', (tester) async {
      final app = await openNewOrder(tester);
      app.vehicles.lookupError = const ApiException.network();
      await typePlate(tester, 'SBD1357');
      expect(find.text('No pudimos buscar la patente.'), findsOneWidget);
      app.vehicles.lookupError = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Vehículo encontrado'), findsOneWidget);
    });

    testWidgets('vehículo no encontrado: alta rápida con marca, modelo y año', (
      tester,
    ) async {
      await openNewOrder(tester);
      await typePlate(tester, 'ZZZ999');
      expect(find.textContaining('Es un vehículo nuevo'), findsOneWidget);
      expect(field('Marca'), findsOneWidget);
      expect(field('Modelo'), findsOneWidget);
      expect(field('Año'), findsOneWidget);
      expect(find.text('Cliente existente'), findsOneWidget);
    });
  });

  group('crear la orden', () {
    testWidgets('vehículo existente: motivo con atajos, km, fecha y éxito', (
      tester,
    ) async {
      final app = await openNewOrder(tester);
      await typePlate(tester, 'SBD1357');
      await tester.tap(find.widgetWithText(ActionChip, 'Ruido'));
      await tester.tap(find.widgetWithText(ActionChip, 'Frenos'));
      await tester.tap(
        find.widgetWithText(ActionChip, 'Ruido'),
      ); // sin duplicar (no existe: no-op)
      await tester.pump();
      expect(
        tester.widget<TextField>(field('Motivo de ingreso')).controller!.text,
        'Ruido, Frenos',
      );
      await tester.enterText(field('Kilometraje actual'), '123456');
      await tester.tap(find.text('Mañana 18:00'));
      await tester.pump();
      await tester.tap(find.text('Crear orden'));
      await tester.pumpAndSettle();

      final c = app.repo.created.single;
      expect(c['vehicleId'], 'veh-9');
      expect(c['customerId'], 'cust-9');
      expect(c['complaint'], 'Ruido, Frenos');
      expect(c['mileage'], 123456);
      expect(
        DateTime.parse(c['promisedAt'] as String).toUtc().hour,
        21,
      ); // 18:00 Montevideo
      expect(c['key'], matches(RegExp(r'^[0-9a-f]{32}$')));

      expect(find.text('Orden OT-000101 creada'), findsOneWidget);
      expect(
        find.text('El vehículo SBD1357 de Ana Pérez ya está en el taller.'),
        findsOneWidget,
      );
    });

    testWidgets('kilometraje menor al último: aviso en el éxito', (
      tester,
    ) async {
      final app = await openNewOrder(tester);
      app.repo.nextWarnings = ['MILEAGE_DECREASED'];
      await typePlate(tester, 'SBD1357');
      await tester.enterText(field('Kilometraje actual'), '10');
      await tester.tap(find.text('Crear orden'));
      await tester.pumpAndSettle();
      expect(find.textContaining('menor al último registrado'), findsOneWidget);
    });

    testWidgets(
      '"Registrar recepción" lleva a la pestaña Recepción de la orden',
      (tester) async {
        await openNewOrder(tester);
        await typePlate(tester, 'SBD1357');
        await tester.tap(find.text('Crear orden'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Registrar recepción'));
        await tester.pumpAndSettle();
        expect(
          find.text('Todavía no se registró la recepción'),
          findsOneWidget,
        );
        expect(
          find.text('OT-000101'),
          findsNothing,
        ); // ya es el detalle (título con el número de la orden cargada)
      },
    );

    testWidgets('sin reception.write no se ofrece registrar la recepción', (
      tester,
    ) async {
      await openNewOrder(
        tester,
        permissions: [...technicianPermissions, 'work_orders.create'],
      );
      await typePlate(tester, 'SBD1357');
      await tester.tap(find.text('Crear orden'));
      await tester.pumpAndSettle();
      expect(find.text('Ver orden'), findsOneWidget);
      expect(find.text('Registrar recepción'), findsNothing);
    });

    testWidgets('"Nueva orden" vuelve al formulario vacío con clave nueva', (
      tester,
    ) async {
      final app = await openNewOrder(tester);
      await typePlate(tester, 'SBD1357');
      await tester.tap(find.text('Crear orden'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nueva orden'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field('Patente')).controller!.text, '');
      await typePlate(tester, 'SBD1357');
      await tester.tap(find.text('Crear orden'));
      await tester.pumpAndSettle();
      expect(app.repo.created, hasLength(2));
      expect(app.repo.created[0]['key'], isNot(app.repo.created[1]['key']));
    });

    testWidgets('validación local: matrícula vacía y cliente sin elegir', (
      tester,
    ) async {
      final app = await openNewOrder(tester);
      await tester.tap(find.text('Crear orden'));
      await tester.pump();
      expect(find.text('Completá este campo.'), findsOneWidget);
      await typePlate(tester, 'ZZZ999');
      await tester.tap(find.text('Crear orden'));
      await tester.pump();
      expect(find.text('Elegí un cliente o creá uno nuevo.'), findsOneWidget);
      expect(app.repo.created, isEmpty);
      expect(app.vehicles.creates, isEmpty);
    });
  });

  group('vehículo y cliente nuevos', () {
    testWidgets(
      'cliente nuevo + vehículo nuevo: se crean en orden y la orden queda a su nombre',
      (tester) async {
        final app = await openNewOrder(tester);
        await typePlate(tester, 'ZZZ999');
        await tester.enterText(field('Marca'), 'Ford');
        await tester.enterText(field('Modelo'), 'Ka');
        await tester.enterText(field('Año'), '2015');
        await tester.tap(find.text('Cliente nuevo'));
        await tester.pump();
        await tester.enterText(field('Nombre completo'), 'Juan Gómez');
        await tester.enterText(field('Teléfono'), '099 123 456');
        await tester.tap(find.text('Crear orden'));
        await tester.pumpAndSettle();

        expect(app.customers.creates.single, {
          'fullName': 'Juan Gómez',
          'phone': '+59899123456',
        });
        final v = app.vehicles.creates.single;
        expect(v['plate'], 'ZZZ999');
        expect(v['brand'], 'Ford');
        expect(v['year'], 2015);
        expect(app.repo.created.single['vehicleId'], 'veh-1');
        expect(find.text('Orden OT-000101 creada'), findsOneWidget);
        expect(
          find.text('El vehículo ZZZ999 de Juan Gómez ya está en el taller.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('cliente existente: se elige con el buscador', (tester) async {
      final app = await openNewOrder(tester);
      await typePlate(tester, 'ZZZ999');
      await tester.tap(find.text('Elegir cliente'));
      await tester.pumpAndSettle();
      expect(
        find.text('Lucía Fernández'),
        findsOneWidget,
      ); // primeros resultados al abrir
      await tester.enterText(field('Buscar cliente'), 'Fern');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(app.customers.searches.last, 'Fern');
      await tester.tap(find.text('Lucía Fernández'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar'), findsOneWidget);
      await tester.tap(find.text('Crear orden'));
      await tester.pumpAndSettle();
      expect(app.customers.creates, isEmpty);
      expect(app.vehicles.creates.single['customerId'], 'cust-L');
    });

    testWidgets('teléfono y año inválidos se marcan en su campo', (
      tester,
    ) async {
      final app = await openNewOrder(tester);
      await typePlate(tester, 'ZZZ999');
      await tester.enterText(field('Año'), '1800');
      await tester.tap(find.text('Cliente nuevo'));
      await tester.pump();
      await tester.enterText(field('Nombre completo'), 'Juan');
      await tester.enterText(field('Teléfono'), '123');
      await tester.tap(find.text('Crear orden'));
      await tester.pump();
      expect(find.textContaining('teléfono válido'), findsOneWidget);
      expect(find.textContaining('año válido'), findsOneWidget);
      expect(app.customers.creates, isEmpty);
    });

    testWidgets(
      'matrícula duplicada: error en el campo y el cliente creado queda elegido',
      (tester) async {
        final app = await openNewOrder(tester);
        app.vehicles.nextCreateError = const ApiException(
          status: 409,
          code: 'VEHICLE_PLATE_DUPLICATE',
        );
        await typePlate(tester, 'ZZZ999');
        await tester.tap(find.text('Cliente nuevo'));
        await tester.pump();
        await tester.enterText(field('Nombre completo'), 'Juan Gómez');
        await tester.enterText(field('Teléfono'), '099 123 456');
        await tester.tap(find.text('Crear orden'));
        await tester.pumpAndSettle();

        expect(
          find.text('Ya existe un vehículo activo con esa patente.'),
          findsWidgets,
        );
        expect(
          find.textContaining('Cliente creado: Juan Gómez'),
          findsOneWidget,
        );
        expect(
          find.text('Cambiar'),
          findsOneWidget,
        ); // ahora es "cliente existente" elegido

        // Corrige la matrícula y reintenta: el cliente NO se vuelve a crear.
        await typePlate(tester, 'YYY111');
        await tester.tap(find.text('Crear orden'));
        await tester.pumpAndSettle();
        expect(app.customers.creates, hasLength(1));
        expect(app.vehicles.creates.last['plate'], 'YYY111');
        expect(app.vehicles.creates.last['customerId'], 'cust-1');
        expect(find.text('Orden OT-000101 creada'), findsOneWidget);
      },
    );

    testWidgets(
      'falla la orden tras crear el vehículo: avisa y el reintento no duplica',
      (tester) async {
        final app = await openNewOrder(tester);
        app.repo.nextCreateError = const ApiException.network();
        await typePlate(tester, 'ZZZ999');
        await tester.tap(find.text('Cliente nuevo'));
        await tester.pump();
        await tester.enterText(field('Nombre completo'), 'Juan Gómez');
        await tester.enterText(field('Teléfono'), '099 123 456');
        await tester.tap(find.text('Crear orden'));
        await tester.pumpAndSettle();

        expect(find.textContaining('No pudimos conectarnos'), findsOneWidget);
        expect(
          find.textContaining('Ya guardamos parte de los datos'),
          findsOneWidget,
        );
        expect(find.textContaining('Vehículo creado: ZZZ999'), findsOneWidget);
        expect(
          find.text('Vehículo encontrado'),
          findsOneWidget,
        ); // el creado pasa a ser el encontrado

        await tester.tap(find.text('Crear orden'));
        await tester.pumpAndSettle();
        expect(app.customers.creates, hasLength(1));
        expect(app.vehicles.creates, hasLength(1));
        expect(app.repo.created, hasLength(2));
        expect(
          app.repo.created[0]['key'],
          app.repo.created[1]['key'],
        ); // mismo intento, misma clave
        expect(find.text('Orden OT-000101 creada'), findsOneWidget);
      },
    );
  });

  group('asignación', () {
    testWidgets(
      'con work_orders.assign y members.read se elige a quién asignar',
      (tester) async {
        final app = await openNewOrder(
          tester,
          permissions: [...creator, 'work_orders.assign', 'members.read'],
          role: 'ADMIN',
          members: FakeMembersRepository(sampleMembers),
        );
        await typePlate(tester, 'SBD1357');
        await tester.tap(find.byType(DropdownButtonFormField<String?>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Beto Díaz (Mecánico)').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Crear orden'));
        await tester.pumpAndSettle();
        expect(app.repo.assigned.single['membershipId'], 'm-beto');
      },
    );

    testWidgets('si falla la asignación la orden se crea y se avisa', (
      tester,
    ) async {
      final app = await openNewOrder(
        tester,
        permissions: [...creator, 'work_orders.assign', 'members.read'],
        role: 'ADMIN',
        members: FakeMembersRepository(sampleMembers),
      );
      app.repo.nextAssignError = const ApiException(
        status: 422,
        code: 'INVALID_ASSIGNEE',
      );
      await typePlate(tester, 'SBD1357');
      await tester.tap(find.byType(DropdownButtonFormField<String?>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Pérez (Mecánico)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crear orden'));
      await tester.pumpAndSettle();
      expect(find.text('Orden OT-000101 creada'), findsOneWidget);
      expect(find.textContaining('no pudimos asignarla'), findsOneWidget);
    });

    testWidgets('sin esos permisos no hay selector de asignación', (
      tester,
    ) async {
      await openNewOrder(tester);
      await typePlate(tester, 'SBD1357');
      expect(find.text('Asignar a'), findsNothing);
    });
  });
}
