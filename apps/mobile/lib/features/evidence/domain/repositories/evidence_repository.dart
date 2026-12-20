import '../entities/evidence_entities.dart';

abstract interface class EvidenceRepository {
  /// `Idempotency-Key` estable por intento: reintentar con la misma clave devuelve el mismo ticket.
  Future<UploadTicket> createUploadUrl(
    String orderId, {
    required String mimeType,
    required int sizeBytes,
    required EvidenceStage stage,
    required EvidenceVisibility visibility,
    required String idempotencyKey,
    String? fileName,
  });

  Future<EvidenceStatus> confirm(
    String orderId,
    String evidenceId, {
    required String idempotencyKey,
  });

  Future<List<EvidenceItem>> list(String orderId);

  /// `caption`: `null` = no cambiar; para borrar, [clearCaption].
  Future<void> update(
    String evidenceId, {
    EvidenceVisibility? visibility,
    EvidenceStage? stage,
    String? caption,
    bool clearCaption = false,
  });

  Future<void> delete(String evidenceId);

  Future<int> bulkVisibility(
    String orderId,
    List<String> ids,
    EvidenceVisibility visibility,
  );
}
