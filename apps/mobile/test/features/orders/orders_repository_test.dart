import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/network/api_client.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/orders/data/repositories/orders_repository_impl.dart';

import '../../support/fake_adapter.dart';
import '../../support/order_fixtures.dart';

void main() {
  late FakeAdapter adapter;
  late DioOrdersRepository repo;

  setUp(() {
    adapter = FakeAdapter((_) => const FakeResponse(500));
    final dio = Dio(BaseOptions(baseUrl: 'http://x/api/v1'))
      ..httpClientAdapter = adapter
      ..interceptors.add(ProblemDetailsInterceptor());
    repo = DioOrdersRepository(dio);
  });

  test('list arma la query y parsea la página', () async {
    adapter.handler = (_) => FakeResponse(200, {
      'items': [orderJson(number: 12, status: 'IN_REPAIR')],
      'nextCursor': 'abc',
    });
    final page = await repo.list(
      status: WorkOrderStatus.inRepair,
      assigned: 'me',
      q: '  OT-12 ',
      cursor: 'c1',
      limit: 10,
    );
    final req = adapter.requests.single;
    expect(req.path, '/work-orders');
    expect(req.queryParameters, {
      'limit': 10,
      'status': 'IN_REPAIR',
      'assigned': 'me',
      'q': 'OT-12',
      'cursor': 'c1',
    });
    expect(page.nextCursor, 'abc');
    final o = page.items.single;
    expect(o.number, 12);
    expect(o.status, WorkOrderStatus.inRepair);
    expect(o.vehicle.description, 'Toyota Hilux 2018');
    expect(o.assignee?.fullName, 'Ana Pérez');
  });

  test('list omite parámetros vacíos', () async {
    adapter.handler = (_) =>
        const FakeResponse(200, {'items': [], 'nextCursor': null});
    await repo.list(q: '   ');
    expect(adapter.requests.single.queryParameters, {'limit': 25});
  });

  test('estado desconocido del servidor no rompe el parseo', () async {
    adapter.handler = (_) => FakeResponse(200, {
      'items': [orderJson(status: 'NEW_FUTURE_STATUS')],
      'nextCursor': null,
    });
    final page = await repo.list();
    expect(page.items.single.status, WorkOrderStatus.received);
  });

  test('get parsea ítems, notas y transiciones permitidas', () async {
    adapter.handler = (_) => FakeResponse(200, orderDetailJson());
    final d = await repo.get('order-1');
    expect(adapter.requests.single.path, '/work-orders/order-1');
    expect(d.customerComplaint, 'Ruido en el tren delantero');
    expect(d.items.map((i) => i.kind.label), ['Mano de obra', 'Repuesto']);
    expect(d.items.first.quantity, 1.5);
    expect(d.allowedTransitions, [
      WorkOrderStatus.waitingParts,
      WorkOrderStatus.readyForPickup,
    ]);
    expect(d.version, 3);
  });

  test('history parsea el historial', () async {
    adapter.handler = (_) => const FakeResponse(200, {
      'items': [
        {
          'id': 'h1',
          'fromStatus': null,
          'toStatus': 'RECEIVED',
          'note': null,
          'publicNote': 'Recibido',
          'changedBy': {'userId': 'u1', 'fullName': 'Ana Pérez'},
          'changedAt': '2026-12-01T15:00:00.000Z',
        },
      ],
    });
    final h = await repo.history('order-1');
    expect(h.single.fromStatus, isNull);
    expect(h.single.toStatus, WorkOrderStatus.received);
    expect(h.single.changedByName, 'Ana Pérez');
  });

  test('404 llega como ApiException', () async {
    adapter.handler = (_) =>
        const FakeResponse(404, {'code': 'WORK_ORDER_NOT_FOUND'});
    await expectLater(
      repo.get('nope'),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)),
    );
  });
}
