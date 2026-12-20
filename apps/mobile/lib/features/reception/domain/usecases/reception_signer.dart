import '../../../../core/i18n/api_error_messages.dart';
import '../../../evidence/domain/repositories/upload_ports.dart';
import '../entities/reception_model.dart';
import '../repositories/reception_repository.dart';
import '../../../../core/error/api_exception.dart';

enum SignStep { preparing, uploading, signing }

enum SignFailure {
  /// 412: la recepción cambió mientras el cliente firmaba (no se firmó).
  stale,

  /// 409 `RECEPTION_ALREADY_SIGNED`.
  alreadySigned,

  /// 409 `WORK_ORDER_CLOSED`.
  closed,

  /// El PNG no llegó al servidor o es inválido: dibujar de nuevo.
  badImage,

  /// Sin conexión.
  network,
  other,
}

class SignException implements Exception {
  const SignException(this.failure, this.message);

  final SignFailure failure;
  final String message;

  /// ¿Hay que recargar la recepción para seguir?
  bool get needsReload =>
      failure == SignFailure.stale ||
      failure == SignFailure.alreadySigned ||
      failure == SignFailure.closed;

  @override
  String toString() => 'SignException($failure)';
}

/// Clasifica un error de la firma (textos del panel web).
SignException classifySignError(Object error) {
  final e = asApiException(error);
  if (e.isNetwork) {
    return const SignException(
      SignFailure.network,
      'No pudimos subir la firma. Revisá la conexión e intentá de nuevo.',
    );
  }
  switch ((e.status, e.code)) {
    case (412, _):
      return const SignException(
        SignFailure.stale,
        'La recepción cambió mientras el cliente firmaba, así que no se firmó. La recargamos: revisala y pedí la firma de nuevo.',
      );
    case (409, 'RECEPTION_ALREADY_SIGNED'):
      return const SignException(
        SignFailure.alreadySigned,
        'Esta recepción ya fue firmada con otros datos. Recargamos la pantalla.',
      );
    case (409, 'WORK_ORDER_CLOSED'):
      return SignException(SignFailure.closed, apiErrorMessage(e));
    case (409, 'SIGNATURE_NOT_UPLOADED'):
      return const SignException(
        SignFailure.badImage,
        'La imagen de la firma no llegó al servidor. Intentá de nuevo.',
      );
    case (_, 'SIGNATURE_MIME_MISMATCH'):
      return const SignException(
        SignFailure.badImage,
        'La imagen de la firma no es un PNG válido. Dibujala de nuevo.',
      );
    case (_, 'SIGNATURE_TOO_LARGE'):
      return const SignException(
        SignFailure.badImage,
        'La imagen de la firma pesa demasiado. Dibujala de nuevo, con trazos más simples.',
      );
    case (_, 'SIGNATURE_INVALID'):
      return const SignException(
        SignFailure.badImage,
        'La firma no es válida o quedó en blanco. Dibujala de nuevo.',
      );
    default:
      return const SignException(
        SignFailure.other,
        'No pudimos registrar la firma. Intentá de nuevo.',
      );
  }
}

/// Firma de la recepción en 3 pasos: URL de subida → `PUT` del PNG al almacenamiento con los
/// headers exactos → `sign` (con `If-Match` = la versión que el cliente vio).
class ReceptionSigner {
  ReceptionSigner({required this.api, required this.transport});

  final ReceptionRepository api;
  final UploadTransport transport;

  Future<Reception> sign({
    required String orderId,
    required int version,
    required String signedByName,
    required String pngPath,
    required int pngSizeBytes,
    void Function(SignStep step)? onStep,
  }) async {
    try {
      onStep?.call(SignStep.preparing);
      // La URL dura 10 min: si el cliente tardó, el almacenamiento responde 403 y se pide otra.
      for (var attempt = 1; ; attempt++) {
        final ticket = await api.signatureUploadUrl(
          orderId,
          sizeBytes: pngSizeBytes,
          idempotencyKey: 'sig-$orderId-v$version-a$attempt',
        );
        onStep?.call(SignStep.uploading);
        try {
          await transport.put(
            url: ticket.uploadUrl,
            headers: ticket.headers,
            path: pngPath,
            length: pngSizeBytes,
            onProgress: (_) {},
          );
          break;
        } on UploadTransportException catch (t) {
          if (t.kind == TransportFailure.expired && attempt < 2) continue;
          throw SignException(
            t.kind == TransportFailure.network
                ? SignFailure.network
                : SignFailure.badImage,
            'No pudimos subir la firma. Revisá la conexión e intentá de nuevo.',
          );
        }
      }
      onStep?.call(SignStep.signing);
      return await api.sign(
        orderId,
        version: version,
        signedByName: signedByName,
      );
    } on SignException {
      rethrow;
    } catch (e) {
      throw classifySignError(e);
    }
  }
}
