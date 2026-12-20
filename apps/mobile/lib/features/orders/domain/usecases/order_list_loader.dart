import '../../../../domain/work_order_status.dart';
import '../entities/order_entities.dart';
import '../logic/merge.dart';
import '../repositories/orders_repository.dart';

/// Carga la lista de órdenes con filtro de estado MULTI (un flujo por estado, en paralelo) y
/// "cargar más" que avanza todos los flujos con páginas pendientes. Sin estado de UI: testeable.
class OrderListLoader {
  OrderListLoader({
    required OrdersRepository repository,
    required List<WorkOrderStatus> statuses,
    this.assigned,
    this.query,
    this.pageSize = 25,
  }) : _repo = repository,
       _keys = statuses.isEmpty
           ? <WorkOrderStatus?>[null]
           : List<WorkOrderStatus?>.of(statuses);

  final OrdersRepository _repo;
  final String? assigned;
  final String? query;
  final int pageSize;

  /// `null` = sin filtro de estado (un único flujo "todos").
  final List<WorkOrderStatus?> _keys;

  final Map<WorkOrderStatus?, List<OrderSummary>> _items = {};
  final Map<WorkOrderStatus?, String?> _cursors = {};
  final Map<WorkOrderStatus?, bool> _hasMore = {};

  MergedOrders<OrderSummary> get merged => mergeOrderStreams<OrderSummary>(
    [
      for (final k in _keys)
        OrderStream(
          items: _items[k] ?? const [],
          hasMore: _hasMore[k] ?? false,
        ),
    ],
    idOf: (o) => o.id,
    numberOf: (o) => o.number,
  );

  bool get hasMore => _hasMore.values.any((v) => v);

  /// Primera tanda de todos los flujos. Reemplaza lo cargado.
  Future<void> loadFirst() async {
    _items.clear();
    _cursors.clear();
    _hasMore.clear();
    await _fetch(_keys);
  }

  /// Siguiente tanda de los flujos que aún tienen cursor.
  Future<void> loadMore() async {
    final pending = _keys.where((k) => _hasMore[k] == true).toList();
    if (pending.isEmpty) return;
    await _fetch(pending);
  }

  Future<void> _fetch(List<WorkOrderStatus?> keys) async {
    final pages = await Future.wait([
      for (final k in keys)
        _repo.list(
          status: k,
          assigned: assigned,
          q: query,
          cursor: _cursors[k],
          limit: pageSize,
        ),
    ]);
    for (var i = 0; i < keys.length; i++) {
      final k = keys[i];
      _items[k] = [...?_items[k], ...pages[i].items];
      _cursors[k] = pages[i].nextCursor;
      _hasMore[k] = pages[i].nextCursor != null;
    }
  }
}
