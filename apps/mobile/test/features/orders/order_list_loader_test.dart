import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/orders/domain/usecases/order_list_loader.dart';

import '../../support/order_fixtures.dart';

void main() {
  test('sin estados: un único flujo "todos" y paginación por cursor', () async {
    final repo = FakeOrdersRepository([for (var i = 1; i <= 5; i++) order(i)]);
    final loader = OrderListLoader(
      repository: repo,
      statuses: const [],
      pageSize: 2,
    );
    await loader.loadFirst();
    expect(loader.merged.items.map((o) => o.number), [5, 4]);
    expect(loader.hasMore, isTrue);
    expect(repo.calls.single['status'], isNull);

    await loader.loadMore();
    expect(loader.merged.items.map((o) => o.number), [5, 4, 3, 2]);
    await loader.loadMore();
    expect(loader.merged.items.map((o) => o.number), [5, 4, 3, 2, 1]);
    expect(loader.hasMore, isFalse);

    final before = repo.calls.length;
    await loader.loadMore(); // sin cursor pendiente: no llama
    expect(repo.calls.length, before);
  });

  test('varios estados: una consulta por estado y unión por número', () async {
    final repo = FakeOrdersRepository([
      order(1, status: WorkOrderStatus.received),
      order(2, status: WorkOrderStatus.inRepair),
      order(3, status: WorkOrderStatus.received),
      order(4, status: WorkOrderStatus.inRepair),
      order(5, status: WorkOrderStatus.delivered),
    ]);
    final loader = OrderListLoader(
      repository: repo,
      statuses: [WorkOrderStatus.received, WorkOrderStatus.inRepair],
      pageSize: 25,
    );
    await loader.loadFirst();
    expect(repo.calls.map((c) => c['status']), [
      WorkOrderStatus.received,
      WorkOrderStatus.inRepair,
    ]);
    expect(loader.merged.items.map((o) => o.number), [4, 3, 2, 1]);
  });

  test(
    'varios estados con páginas: el orden se mantiene correcto al paginar',
    () async {
      final repo = FakeOrdersRepository([
        for (var i = 1; i <= 6; i++)
          order(
            i,
            status: i.isOdd
                ? WorkOrderStatus.received
                : WorkOrderStatus.inRepair,
          ),
      ]);
      final loader = OrderListLoader(
        repository: repo,
        statuses: [WorkOrderStatus.received, WorkOrderStatus.inRepair],
        pageSize: 2,
      );
      await loader.loadFirst();
      // received: 5,3 (falta 1) · inRepair: 6,4 (falta 2). Lo no cargado es < 4: el corte es 4 y
      // solo 6, 5 y 4 son seguros (el 3 podría quedar detrás de un 2 aún no cargado).
      expect(loader.merged.items.map((o) => o.number), [6, 5, 4]);
      await loader.loadMore();
      expect(loader.merged.items.map((o) => o.number), [6, 5, 4, 3, 2, 1]);
      expect(loader.hasMore, isFalse);
    },
  );

  test('envía assigned y q a cada consulta', () async {
    final repo = FakeOrdersRepository([order(1)]);
    final loader = OrderListLoader(
      repository: repo,
      statuses: [WorkOrderStatus.received],
      assigned: 'me',
      query: 'SBD',
    );
    await loader.loadFirst();
    expect(repo.calls.single['assigned'], 'me');
    expect(repo.calls.single['q'], 'SBD');
  });

  test('loadFirst reemplaza lo cargado', () async {
    final repo = FakeOrdersRepository([order(1), order(2)]);
    final loader = OrderListLoader(
      repository: repo,
      statuses: const [],
      pageSize: 1,
    );
    await loader.loadFirst();
    await loader.loadMore();
    expect(loader.merged.items, hasLength(2));
    await loader.loadFirst();
    expect(loader.merged.items, hasLength(1));
  });
}
