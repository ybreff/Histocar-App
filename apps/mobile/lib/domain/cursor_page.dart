/// Página con cursor opaco (`{items, nextCursor}`).
class CursorPage<T> {
  const CursorPage({required this.items, required this.nextCursor});

  final List<T> items;
  final String? nextCursor;
}
