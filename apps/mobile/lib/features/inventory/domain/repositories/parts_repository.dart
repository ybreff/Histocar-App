import '../entities/part.dart';

abstract interface class PartsRepository {
  /// `GET /inventory/parts` (activos). Busca por código, nombre, marca o código de barras.
  Future<List<Part>> search(String q, {int limit = 8});

  /// `GET /inventory/parts/:id`. `null` si ya no existe (404).
  Future<Part?> get(String id);
}
