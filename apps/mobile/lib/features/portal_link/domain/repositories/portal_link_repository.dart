import '../entities/portal_link_entities.dart';

abstract interface class PortalLinkRepository {
  Future<PortalLinkStatus> status(String orderId);

  /// Genera un enlace (revoca el anterior). El token se deriva de [idempotencyKey]: reintentar con
  /// la misma clave devuelve el mismo enlace.
  Future<PortalLinkCreated> create(
    String orderId, {
    required String idempotencyKey,
  });

  Future<void> revoke(String orderId);
}
