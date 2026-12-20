import '../../../../domain/money.dart';
import '../entities/estimate_entities.dart';

abstract interface class EstimatesRepository {
  /// Todas las versiones de la orden, la más nueva primero.
  Future<List<EstimateSummary>> list(String orderId);

  Future<Estimate> get(String id);

  /// Crea el BORRADOR de la versión siguiente. Solo puede haber uno por orden
  /// (`409 ESTIMATE_DRAFT_EXISTS`).
  Future<Estimate> create(
    String orderId, {
    required String idempotencyKey,
    Currency? currency,
    String? copyFromEstimateId,
    bool fromWorkOrderItems = false,
  });

  /// Reemplazo total del borrador. `If-Match` = [rowVersion].
  Future<Estimate> update(
    String id, {
    required int rowVersion,
    required Map<String, Object?> body,
  });

  /// Elimina un borrador.
  Future<void> delete(String id, {required int rowVersion});

  /// DRAFT → SENT: congela el contenido y deja SUPERSEDED al SENT anterior.
  Future<SendResult> send(String id, {required int rowVersion});

  /// Registra la respuesta del cliente (presencial, teléfono u otro).
  Future<DecideResult> decide(
    String id, {
    required bool approved,
    required DecisionChannel channel,
    required String decidedByName,
    required String idempotencyKey,
    String? reason,
  });
}
