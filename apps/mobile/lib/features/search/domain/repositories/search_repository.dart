import '../entities/search_entities.dart';

abstract interface class SearchRepository {
  /// Patente, nombre (tolera errores de tipeo), teléfono, documento o número de orden.
  Future<SearchResults> search(String q);
}
