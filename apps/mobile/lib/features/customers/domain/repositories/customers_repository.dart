import '../entities/customer_entities.dart';
import '../../../../domain/cursor_page.dart';

abstract interface class CustomersRepository {
  /// Búsqueda por nombre (difusa), teléfono o documento. Sin [q], por nombre.
  Future<CursorPage<Customer>> list({String? q, String? cursor, int limit = 8});

  Future<Customer> get(String id);

  /// Alta rápida: persona con nombre y teléfono (se normaliza a E.164 en el servidor).
  Future<Customer> create({required String fullName, required String? phone});
}
