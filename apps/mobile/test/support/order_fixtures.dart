import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/orders/domain/entities/order_entities.dart';
import 'package:gestiontm_mobile/domain/cursor_page.dart';
import 'package:gestiontm_mobile/features/orders/data/mappers/order_mappers.dart';
import 'package:gestiontm_mobile/features/orders/domain/entities/order_requests.dart';
import 'package:gestiontm_mobile/features/orders/domain/repositories/orders_repository.dart';

Map<String, dynamic> orderJson({
  int number = 1,
  String status = 'RECEIVED',
  String? id,
  String? promisedAt,
  String plate = 'SBD1357',
}) => {
  'id': id ?? 'order-$number',
  'number': number,
  'status': status,
  'vehicle': {
    'id': 'v1',
    'plate': plate,
    'brand': 'Toyota',
    'model': 'Hilux',
    'year': 2018,
  },
  'customer': {'id': 'c1', 'fullName': 'Juan Gómez', 'phone': '+59899123456'},
  'assignee': {
    'membershipId': 'm1',
    'fullName': 'Ana Pérez',
    'role': 'TECHNICIAN',
  },
  'promisedAt': promisedAt,
  'receivedAt': '2026-12-01T15:00:00.000Z',
  'deliveredAt': null,
  'version': 3,
  'createdAt': '2026-12-01T15:00:00.000Z',
  'updatedAt': '2026-12-01T15:00:00.000Z',
};

Map<String, dynamic> orderDetailJson({
  int number = 1,
  String status = 'IN_REPAIR',
}) => {
  ...orderJson(number: number, status: status),
  'customerComplaint': 'Ruido en el tren delantero',
  'diagnosis': 'Rótula gastada',
  'publicNote': null,
  'createdBy': 'u1',
  'items': [
    {
      'id': 'i1',
      'kind': 'LABOR',
      'description': 'Cambio de rótula',
      'quantity': 1.5,
      'done': true,
      'sortOrder': 0,
    },
    {
      'id': 'i2',
      'kind': 'PART',
      'description': 'Rótula inferior',
      'quantity': 2,
      'done': false,
      'sortOrder': 1,
    },
  ],
  'allowedTransitions': ['WAITING_PARTS', 'READY_FOR_PICKUP'],
};

OrderSummary order(
  int number, {
  WorkOrderStatus status = WorkOrderStatus.received,
  String? id,
}) => orderSummaryFromJson(
  orderJson(number: number, status: status.wire, id: id),
);

/// Repositorio en memoria con paginación por cursor (índice) y filtro por estado.
class FakeOrdersRepository implements OrdersRepository {
  FakeOrdersRepository(
    this.data, {
    this.detail,
    this.historyEntries = const [],
  });

  final List<OrderSummary> data;
  final Map<String, dynamic>? detail;
  final List<Map<String, dynamic>> historyEntries;
  final List<Map<String, Object?>> calls = [];
  Object? error;

  @override
  Future<CursorPage<OrderSummary>> list({
    WorkOrderStatus? status,
    String? assigned,
    String? q,
    String? cursor,
    String? vehicleId,
    int limit = 25,
  }) async {
    calls.add({
      'status': status,
      'assigned': assigned,
      'q': q,
      'cursor': cursor,
      'limit': limit,
    });
    if (error != null) throw error!;
    var rows =
        data
            .where((o) => status == null || o.status == status)
            .where((o) => vehicleId == null || o.vehicle.id == vehicleId)
            .toList()
          ..sort((a, b) => b.number.compareTo(a.number));
    if (q != null) {
      rows = rows
          .where((o) => o.vehicle.plate.contains(q.toUpperCase()))
          .toList();
    }
    final start = cursor == null ? 0 : int.parse(cursor);
    final end = (start + limit).clamp(0, rows.length);
    return CursorPage(
      items: rows.sublist(start, end),
      nextCursor: end < rows.length ? '$end' : null,
    );
  }

  @override
  Future<WorkOrderDetail> get(String id) async {
    if (error != null) throw error!;
    return workOrderDetailFromJson(live);
  }

  @override
  Future<List<StatusHistoryEntry>> history(String id) async => [
    for (final e in historyEntries) statusHistoryEntryFromJson(e),
  ];

  /// Creaciones registradas (`create`) y asignaciones (`assign`).
  final List<Map<String, Object?>> created = [];
  final List<Map<String, Object?>> assigned = [];
  Object? nextCreateError;
  Object? nextAssignError;
  List<String> nextWarnings = const [];
  int _createdSeq = 100;
  final Map<String, CreatedOrder> _byKey = {};

  @override
  Future<CreatedOrder> create({
    required String vehicleId,
    required String customerId,
    required String idempotencyKey,
    String? complaint,
    int? mileage,
    String? promisedAt,
  }) async {
    created.add({
      'vehicleId': vehicleId,
      'customerId': customerId,
      'complaint': complaint,
      'mileage': mileage,
      'promisedAt': promisedAt,
      'key': idempotencyKey,
    });
    final e = nextCreateError;
    if (e != null) {
      nextCreateError = null;
      throw e;
    }
    // Idempotencia como el servidor: misma clave => misma orden.
    final replay = _byKey[idempotencyKey];
    if (replay != null) return replay;
    final n = ++_createdSeq;
    final json = {
      ...orderDetailJson(number: n, status: 'RECEIVED'),
      'id': 'new-$n',
      'customerComplaint': complaint,
      'allowedTransitions': ['DIAGNOSING', 'CANCELLED'],
      'items': <Map<String, dynamic>>[],
    };
    final result = CreatedOrder(
      order: workOrderDetailFromJson(json),
      warnings: nextWarnings,
    );
    _byKey[idempotencyKey] = result;
    return result;
  }

  @override
  Future<void> assign(String id, String? membershipId) async {
    assigned.add({'id': id, 'membershipId': membershipId});
    final e = nextAssignError;
    if (e != null) {
      nextAssignError = null;
      throw e;
    }
  }

  /// Escrituras registradas: `{op, id, version, ...}`.
  final List<Map<String, Object?>> writes = [];

  /// Si no es null, la próxima escritura falla con esto (y se limpia).
  Object? nextWriteError;

  /// Detalle "vivo": las escrituras exitosas lo modifican e incrementan la versión.
  late Map<String, dynamic> live = Map<String, dynamic>.of(
    detail ?? orderDetailJson(),
  );

  void _failIfNeeded() {
    final e = nextWriteError;
    if (e != null) {
      nextWriteError = null;
      throw e;
    }
  }

  @override
  Future<WorkOrderDetail> changeStatus(
    String id, {
    required WorkOrderStatus to,
    required int version,
    String? note,
    String? publicNote,
    bool approvalOverride = false,
  }) async {
    writes.add({
      'op': 'status',
      'id': id,
      'version': version,
      'to': to,
      'note': note,
      'publicNote': publicNote,
      'override': approvalOverride,
    });
    _failIfNeeded();
    live = {
      ...live,
      'status': to.wire,
      'version': (live['version'] as int) + 1,
      'allowedTransitions': [for (final t in to.allowedTransitions) t.wire],
    };
    return workOrderDetailFromJson(live);
  }

  @override
  Future<WorkOrderDetail> update(
    String id, {
    required int version,
    required OrderPatch patch,
  }) async {
    writes.add({
      'op': 'update',
      'id': id,
      'version': version,
      'fields': patch.fields,
    });
    _failIfNeeded();
    live = {...live, ...patch.fields, 'version': (live['version'] as int) + 1};
    return workOrderDetailFromJson(live);
  }

  @override
  Future<ItemsResult> setItems(
    String id, {
    required int version,
    required List<Map<String, Object?>> items,
    String? currency,
  }) async {
    writes.add({
      'op': 'items',
      'id': id,
      'version': version,
      'items': items,
      'currency': ?currency,
    });
    _failIfNeeded();
    final newItems = [
      for (var i = 0; i < items.length; i++)
        {
          'id': items[i]['id'] ?? 'new-$i',
          'kind': items[i]['kind'],
          'description': items[i]['description'],
          'quantity': items[i]['quantity'],
          'done': items[i]['done'],
          'sortOrder': i,
          // Lo que el servidor devuelve del ítem: repuesto y precios si viajaron.
          if (items[i].containsKey('partId')) 'partId': items[i]['partId'],
          if (items[i]['unitPrice'] != null) ...{
            'unitPrice': items[i]['unitPrice'],
            'discountPct': items[i]['discountPct'] ?? 0,
            'taxRate': items[i]['taxRate'] ?? 0.22,
          },
        },
    ];
    live = {
      ...live,
      'items': newItems,
      'currency': ?currency,
      'version': (live['version'] as int) + 1,
    };
    return ItemsResult(
      items: [for (final i in newItems) workOrderItemFromJson(i)],
      version: live['version'] as int,
    );
  }
}

/// Orden de un vehículo concreto (para probar el aviso de "ya tiene una orden abierta").
OrderSummary orderForVehicle(
  int number,
  String vehicleId, {
  WorkOrderStatus status = WorkOrderStatus.received,
}) {
  final j = orderJson(number: number, status: status.wire);
  (j['vehicle'] as Map<String, dynamic>)['id'] = vehicleId;
  return orderSummaryFromJson(j);
}

/// Orden abierta con fecha de entrega prometida.
OrderSummary orderPromised(
  int number,
  String promisedAt, {
  WorkOrderStatus status = WorkOrderStatus.inRepair,
}) => orderSummaryFromJson(
  orderJson(number: number, status: status.wire, promisedAt: promisedAt),
);
