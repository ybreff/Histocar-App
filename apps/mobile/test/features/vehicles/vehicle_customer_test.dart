import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/customers/domain/entities/customer_entities.dart';
import 'package:gestiontm_mobile/features/vehicles/domain/entities/vehicle_entities.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_fixtures.dart';
import '../../support/customer_vehicle_fakes.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';
import '../../support/search_notification_fakes.dart';

import 'package:gestiontm_mobile/features/search/domain/entities/search_entities.dart';

// Mismos ids que el vehículo y el cliente de `orderJson` (v1 / c1).
const vehicle = Vehicle(
  id: 'v1',
  customerId: 'c1',
  ownerName: 'Juan Gómez',
  plate: 'SBD1357',
  brand: 'Toyota',
  model: 'Hilux',
  year: 2018,
  vin: '9BR53ZEC4G4012345',
  color: 'Blanco',
);

final searchResults = const SearchResults(
  vehicles: [
    VehicleHit(
      id: 'v1',
      plate: 'SBD1357',
      customerName: 'Juan Gómez',
      brand: 'Toyota',
      model: 'Hilux',
    ),
  ],
  customers: [
    CustomerHit(id: 'c1', fullName: 'Juan Gómez', phone: '+59899123456'),
  ],
);

Future<TestApp> open(
  WidgetTester tester, {
  List<String> permissions = technicianPermissions,
  void Function(FakeVehiclesRepository v)? configure,
}) async {
  final vehicles = FakeVehiclesRepository([vehicle]);
  vehicles.readingList.addAll(const [
    MileageReading(
      id: 'r2',
      value: 120000,
      readAt: '2026-12-01T15:00:00.000Z',
      source: 'RECEPTION',
    ),
    MileageReading(
      id: 'r1',
      value: 100000,
      readAt: '2026-06-01T15:00:00.000Z',
      source: 'WORKSHOP_MANUAL',
    ),
  ]);
  configure?.call(vehicles);
  final app = TestApp(
    api: FakeAuthRepository()..onRefresh = (_) async => grant(),
    store: InMemoryRefreshTokenStore('rt'),
    repo: FakeOrdersRepository([
      orderForVehicle(7, 'v1', status: WorkOrderStatus.inRepair),
      orderForVehicle(3, 'v1', status: WorkOrderStatus.delivered),
    ]),
    vehicles: vehicles,
    customers: FakeCustomersRepository([
      const Customer(
        id: 'c1',
        fullName: 'Juan Gómez',
        phone: '+59899123456',
        email: 'juan@ejemplo.uy',
        documentId: '1.234.567-8',
      ),
    ]),
    search: FakeSearchRepository(searchResults),
    permissions: permissions,
    role: 'RECEPTIONIST',
  );
  await app.pump(tester);
  tester.view.physicalSize = const Size(1000, 4000);
  await tester.pumpAndSettle();
  return app;
}

Future<void> viaSearch(WidgetTester tester, String resultText) async {
  await tester.tap(find.text('Buscar').last);
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextField, 'Buscar'), 'sbd');
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
  await tester.tap(find.text(resultText));
  await tester.pumpAndSettle();
}

void main() {
  group('ficha del vehículo', () {
    testWidgets('datos, dueño, lecturas de kilometraje y órdenes', (
      tester,
    ) async {
      await open(tester);
      await viaSearch(tester, 'SBD1357 · Toyota Hilux');
      expect(find.text('SBD1357'), findsWidgets);
      expect(find.text('Toyota Hilux 2018'), findsOneWidget);
      expect(find.textContaining('VIN 9BR53ZEC4G4012345'), findsOneWidget);
      expect(find.text('Dueño: Juan Gómez'), findsOneWidget);
      expect(find.text('120.000 km'), findsOneWidget);
      expect(find.textContaining('Recepción'), findsWidgets);
      expect(find.text('100.000 km'), findsOneWidget);
      expect(find.text('OT-000007'), findsOneWidget);
      expect(find.text('OT-000003'), findsOneWidget);
    });

    testWidgets('registrar kilometraje: valida, guarda y muestra la lectura', (
      tester,
    ) async {
      final app = await open(tester);
      await viaSearch(tester, 'SBD1357 · Toyota Hilux');
      await tester.tap(find.text('Registrar kilometraje'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '99999999');
      await tester.tap(find.text('Guardar'));
      await tester.pump();
      expect(find.textContaining('número entero entre 0 y'), findsOneWidget);
      expect(app.vehicles.addedReadings, isEmpty);

      await tester.enterText(find.byType(TextField), '130000');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(app.vehicles.addedReadings, [130000]);
      expect(find.text('Kilometraje guardado.'), findsOneWidget);
      expect(find.text('130.000 km'), findsOneWidget);
    });

    testWidgets('un kilometraje menor al último se guarda con aviso', (
      tester,
    ) async {
      final app = await open(tester);
      app.vehicles.nextReadingDecreased = true;
      await viaSearch(tester, 'SBD1357 · Toyota Hilux');
      await tester.tap(find.text('Registrar kilometraje'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '5');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('menor que la última lectura'),
        findsOneWidget,
      );
    });

    testWidgets('error al registrar: mensaje claro', (tester) async {
      final app = await open(tester);
      app.vehicles.readingError = const ApiException.network();
      await viaSearch(tester, 'SBD1357 · Toyota Hilux');
      await tester.tap(find.text('Registrar kilometraje'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '5');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No pudimos conectarnos'), findsOneWidget);
    });

    testWidgets(
      '"Nueva orden" solo con work_orders.create y abre el alta con la matrícula',
      (tester) async {
        await open(tester, permissions: technicianPermissions);
        await viaSearch(tester, 'SBD1357 · Toyota Hilux');
        expect(find.text('Nueva orden'), findsNothing);
      },
    );

    testWidgets(
      'con permiso, "Nueva orden" precarga la matrícula y busca el vehículo',
      (tester) async {
        final app = await open(
          tester,
          permissions: [...technicianPermissions, 'work_orders.create'],
        );
        await viaSearch(tester, 'SBD1357 · Toyota Hilux');
        await tester.tap(find.text('Nueva orden'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TextField>(find.widgetWithText(TextField, 'Patente'))
              .controller!
              .text,
          'SBD1357',
        );
        expect(app.vehicles.lookups, contains('SBD1357'));
        expect(find.text('Vehículo encontrado'), findsOneWidget);
      },
    );

    testWidgets('tocar una orden de la ficha abre su detalle', (tester) async {
      await open(tester);
      await viaSearch(tester, 'SBD1357 · Toyota Hilux');
      await tester.tap(find.text('OT-000007'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(Tab, 'Historial'), findsOneWidget);
    });

    testWidgets('vehículo inexistente: error con reintento', (tester) async {
      await open(tester, configure: (v) => v.vehicles.clear());
      await viaSearch(tester, 'SBD1357 · Toyota Hilux');
      expect(find.text('No pudimos cargar el vehículo'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
    });
  });

  group('ficha del cliente', () {
    testWidgets(
      'contacto, vehículos y órdenes recientes (armadas desde sus vehículos)',
      (tester) async {
        await open(tester);
        await viaSearch(tester, '+59899123456');
        expect(find.text('Juan Gómez'), findsWidgets);
        expect(find.text('Documento: 1.234.567-8'), findsOneWidget);
        expect(find.text('juan@ejemplo.uy'), findsOneWidget);
        expect(find.byTooltip('Llamar'), findsOneWidget);
        expect(find.byTooltip('WhatsApp'), findsOneWidget);
        expect(find.text('SBD1357 · Toyota Hilux 2018'), findsOneWidget);
        // Más nueva primero.
        final newer = tester
            .getTopLeft(find.textContaining('OT-000007 · SBD1357'))
            .dy;
        final older = tester
            .getTopLeft(find.textContaining('OT-000003 · SBD1357'))
            .dy;
        expect(newer, lessThan(older));
      },
    );

    testWidgets('desde el cliente se llega al vehículo', (tester) async {
      await open(tester);
      await viaSearch(tester, '+59899123456');
      await tester.tap(find.text('SBD1357 · Toyota Hilux 2018'));
      await tester.pumpAndSettle();
      expect(find.text('Dueño: Juan Gómez'), findsOneWidget);
    });

    testWidgets('desde la ficha del vehículo se llega al dueño', (
      tester,
    ) async {
      await open(tester);
      await viaSearch(tester, 'SBD1357 · Toyota Hilux');
      await tester.tap(find.text('Dueño: Juan Gómez'));
      await tester.pumpAndSettle();
      expect(find.text('Documento: 1.234.567-8'), findsOneWidget);
    });
  });

  testWidgets(
    'desde la orden: la matrícula y el cliente de la cabecera abren sus fichas',
    (tester) async {
      await open(tester);
      await tester.tap(find.text('Órdenes').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OT-000007'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('SBD1357 ·').first);
      await tester.pumpAndSettle();
      expect(find.text('Dueño: Juan Gómez'), findsOneWidget);
      await tester.pageBackOrPop();
      await tester.tap(find.text('Juan Gómez').first);
      await tester.pumpAndSettle();
      expect(find.text('Documento: 1.234.567-8'), findsOneWidget);
    },
  );
}

extension on WidgetTester {
  Future<void> pageBackOrPop() async {
    await binding.handlePopRoute();
    await pumpAndSettle();
  }
}
