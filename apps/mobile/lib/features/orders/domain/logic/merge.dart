/// Unión de flujos de órdenes. La API acepta UN solo `status` por consulta: con varios estados se
/// lanza un flujo (lista paginada por cursor) por estado y se unen por número descendente.
/// Port de `apps/web/src/modules/work-orders/list/merge.ts`.
class OrderStream<T> {
  const OrderStream({required this.items, required this.hasMore});

  /// Ya cargadas, en el orden de la API (número descendente).
  final List<T> items;

  /// ¿Quedan páginas por pedir (`nextCursor`)?
  final bool hasMore;
}

class MergedOrders<T> {
  const MergedOrders({required this.items, required this.hasMore});

  final List<T> items;
  final bool hasMore;
}

/// Une los flujos por `number` descendente de forma estable (empate: gana el flujo anterior).
///
/// Para que el orden sea correcto al paginar solo se muestran las órdenes con número >= al corte:
/// una orden antigua de un flujo ya completo no puede aparecer antes de otra más nueva que todavía
/// no llegó de un flujo pendiente. Una orden duplicada (cambió de estado entre páginas) sale una vez.
MergedOrders<T> mergeOrderStreams<T>(
  List<OrderStream<T>> streams, {
  required String Function(T) idOf,
  required int Function(T) numberOf,
}) {
  int? bound;
  for (final s in streams) {
    if (!s.hasMore || s.items.isEmpty) continue;
    final lowest = s.items.map(numberOf).reduce((a, b) => a < b ? a : b);
    if (bound == null || lowest > bound) bound = lowest;
  }
  final ranked = <({T item, int streamIndex, int index})>[
    for (var si = 0; si < streams.length; si++)
      for (var i = 0; i < streams[si].items.length; i++)
        (item: streams[si].items[i], streamIndex: si, index: i),
  ];
  ranked.sort((a, b) {
    final byNumber = numberOf(b.item).compareTo(numberOf(a.item));
    if (byNumber != 0) return byNumber;
    final byStream = a.streamIndex.compareTo(b.streamIndex);
    return byStream != 0 ? byStream : a.index.compareTo(b.index);
  });
  final seen = <String>{};
  final items = <T>[];
  for (final r in ranked) {
    if (bound != null && numberOf(r.item) < bound) continue;
    if (!seen.add(idOf(r.item))) continue;
    items.add(r.item);
  }
  return MergedOrders(items: items, hasMore: streams.any((s) => s.hasMore));
}
