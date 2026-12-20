import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_fixtures.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';
import '../../support/search_notification_fakes.dart';

import 'package:gestiontm_mobile/features/search/domain/entities/search_entities.dart';

const results = SearchResults(
  orders: [
    OrderHit(
      id: 'order-2',
      number: 2,
      status: WorkOrderStatus.inRepair,
      plate: 'SBD1357',
      customerName: 'Juan Gómez',
    ),
  ],
  vehicles: [
    VehicleHit(
      id: 'veh-9',
      plate: 'SBD1357',
      customerName: 'Juan Gómez',
      brand: 'Toyota',
      model: 'Hilux',
    ),
  ],
  customers: [
    CustomerHit(id: 'cust-9', fullName: 'Juan Gómez', phone: '+59899123456'),
  ],
);

void main() {
  Future<TestApp> openSearch(
    WidgetTester tester,
    FakeSearchRepository search,
  ) async {
    final app = TestApp(
      api: FakeAuthRepository()..onRefresh = (_) async => grant(),
      store: InMemoryRefreshTokenStore('rt'),
      repo: FakeOrdersRepository([order(2, status: WorkOrderStatus.inRepair)]),
      search: search,
    );
    await app.pump(tester);
    await tester.tap(find.text('Buscar').last);
    await tester.pumpAndSettle();
    return app;
  }

  Future<void> type(WidgetTester tester, String q) async {
    await tester.enterText(find.widgetWithText(TextField, 'Buscar'), q);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  testWidgets('estado inicial invita a buscar', (tester) async {
    await openSearch(tester, FakeSearchRepository());
    expect(
      find.text('Buscá una orden, un vehículo o un cliente'),
      findsOneWidget,
    );
  });

  testWidgets('espera 250 ms y agrupa órdenes, vehículos y clientes', (
    tester,
  ) async {
    final search = FakeSearchRepository(results);
    await openSearch(tester, search);
    await tester.enterText(find.widgetWithText(TextField, 'Buscar'), 'sbd');
    await tester.pump(const Duration(milliseconds: 100));
    expect(search.queries, isEmpty);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(search.queries, ['sbd']);
    // "Órdenes" también es una etiqueta de la barra inferior: se busca el encabezado del grupo.
    Finder header(String t) =>
        find.descendant(of: find.byType(ListView), matching: find.text(t));
    expect(header('Órdenes'), findsOneWidget);
    expect(header('Vehículos'), findsOneWidget);
    expect(header('Clientes'), findsOneWidget);
    expect(find.text('OT-000002'), findsOneWidget);
    expect(find.text('SBD1357 · Toyota Hilux'), findsOneWidget);
    expect(find.text('+59899123456'), findsOneWidget);
  });

  testWidgets('sin resultados', (tester) async {
    await openSearch(tester, FakeSearchRepository());
    await type(tester, 'nada');
    expect(find.text('Sin resultados'), findsOneWidget);
  });

  testWidgets('borrar la búsqueda vuelve al inicio y no consulta', (
    tester,
  ) async {
    final search = FakeSearchRepository(results);
    await openSearch(tester, search);
    await type(tester, 'sbd');
    await tester.tap(find.byTooltip('Borrar búsqueda'));
    await tester.pumpAndSettle();
    expect(
      find.text('Buscá una orden, un vehículo o un cliente'),
      findsOneWidget,
    );
    expect(search.queries, hasLength(1));
  });

  testWidgets('error de red: mensaje y reintento', (tester) async {
    final search = FakeSearchRepository(results)
      ..error = const ApiException.network();
    await openSearch(tester, search);
    await type(tester, 'sbd');
    expect(find.textContaining('No pudimos conectarnos'), findsOneWidget);
    search.error = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('OT-000002'), findsOneWidget);
  });

  testWidgets('tocar una orden abre su detalle', (tester) async {
    await openSearch(tester, FakeSearchRepository(results));
    await type(tester, 'sbd');
    await tester.tap(find.text('OT-000002'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Tab, 'Historial'), findsOneWidget);
  });
}
