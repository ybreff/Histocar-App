import '../entities/reception_draft.dart';
import '../entities/reception_model.dart';
import '../entities/reception_results.dart';

abstract interface class ReceptionRepository {
  Future<Reception> get(String orderId);

  /// `PUT` con `If-Match: version` (0 la primera vez).
  Future<SaveResult> save(
    String orderId, {
    required int version,
    required ReceptionDraft draft,
  });

  /// `Idempotency-Key` estable por intento: repetir con la misma clave devuelve la misma URL.
  Future<SignatureUploadTicket> signatureUploadUrl(
    String orderId, {
    required int sizeBytes,
    required String idempotencyKey,
  });

  /// `If-Match`: la versión que quien firma VIO.
  Future<Reception> sign(
    String orderId, {
    required int version,
    required String signedByName,
  });
}
