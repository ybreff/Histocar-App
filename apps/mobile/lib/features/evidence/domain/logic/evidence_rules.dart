import 'dart:math';

import '../../../auth/domain/entities/auth_entities.dart';
import '../../../../domain/work_order_status.dart';
import '../entities/evidence_entities.dart';

/// Etapa por defecto según el estado de la orden (igual que `lib/evidence.ts` del panel web).
EvidenceStage defaultStageFor(WorkOrderStatus status) => switch (status) {
  WorkOrderStatus.received => EvidenceStage.reception,
  WorkOrderStatus.diagnosing ||
  WorkOrderStatus.awaitingApproval => EvidenceStage.diagnosis,
  WorkOrderStatus.inRepair ||
  WorkOrderStatus.waitingParts => EvidenceStage.repair,
  WorkOrderStatus.readyForPickup ||
  WorkOrderStatus.delivered ||
  WorkOrderStatus.cancelled => EvidenceStage.finalStage,
};

/// Etapa sellada por la firma de la recepción: el acta incluye las fotos de Ingreso, así que ya no se
/// agregan, mueven ni borran (409 `EVIDENCE_RECEPTION_LOCKED`).
bool isStageLocked(EvidenceStage stage, {required bool receptionSigned}) =>
    stage == EvidenceStage.reception && receptionSigned;

/// ¿Puede el usuario borrar esta evidencia? Nadie si la orden está cerrada (409 `EVIDENCE_ORDER_CLOSED`)
/// o si es de Ingreso con la recepción firmada. Si no, `evidence.delete_any` (OWNER/ADMIN) siempre; el
/// resto, solo lo que subió él mismo en las últimas 24 horas. La API es la autoridad: esto solo oculta
/// el botón.
bool canDeleteEvidence({
  required Set<String> permissions,
  required String userId,
  required EvidenceItem item,
  required DateTime now,
  WorkOrderStatus? orderStatus,
  bool receptionSigned = false,
}) {
  if (orderStatus != null && orderStatus.isTerminal) {
    return false;
  }
  if (isStageLocked(item.stage, receptionSigned: receptionSigned)) {
    return false;
  }
  if (permissions.contains('evidence.delete_any')) {
    return true;
  }
  if (!permissions.contains('evidence.delete')) {
    return false;
  }
  if (item.uploadedByUserId != userId) {
    return false;
  }
  final age = now.difference(DateTime.parse(item.createdAt));
  return age < const Duration(hours: 24);
}

enum UploadRejection { unsupportedType, tooLarge }

/// Validación previa a encolar (la API valida igual al pedir la URL).
UploadRejection? validateForUpload({
  required String mimeType,
  required int sizeBytes,
}) {
  if (mimeType != pdfMime && !isImageMime(mimeType)) {
    return UploadRejection.unsupportedType;
  }
  if (sizeBytes > maxBytesFor(mimeType)) {
    return UploadRejection.tooLarge;
  }
  return null;
}

String uploadRejectionMessage(
  UploadRejection r,
  String mimeType,
) => switch (r) {
  UploadRejection.unsupportedType => 'Ese tipo de archivo no se puede subir. Usá una foto (JPG, PNG, WebP o HEIC).',
  UploadRejection.tooLarge =>
    'El archivo supera el máximo de ${maxBytesFor(mimeType) ~/ (1024 * 1024)} MB.',
};

/// Tipo MIME según la extensión (el selector de imágenes no siempre lo informa).
String? mimeFromFileName(String name) {
  final dot = name.lastIndexOf('.');
  if (dot < 0) {
    return null;
  }
  return switch (name.substring(dot + 1).toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'heif' => 'image/heif',
    'pdf' => pdfMime,
    _ => null,
  };
}

/// Qué hacer con el archivo antes de subirlo.
enum PrepareAction {
  /// Subir tal cual (PDF, o imagen ya liviana).
  keep,

  /// Reducir a lado máximo 2560 px y re-codificar a JPEG (calidad 80).
  compress,

  /// Convertir a JPEG (HEIC/HEIF): el servidor no genera miniatura de HEIC ni lo comparte.
  convertToJpeg,
}

const maxImageSidePx = 2560;
const jpegQuality = 80;
const keepAsIsMaxBytes = 1536 * 1024; // 1,5 MB

PrepareAction decidePreparation({
  required String mimeType,
  required int sizeBytes,
}) {
  if (mimeType == pdfMime) {
    return PrepareAction.keep;
  }
  if (mimeType == 'image/heic' || mimeType == 'image/heif') {
    return PrepareAction.convertToJpeg;
  }
  if (sizeBytes <= keepAsIsMaxBytes) {
    return PrepareAction.keep;
  }
  return PrepareAction.compress;
}

/// Espera antes del reintento número [attempt] (1, 2, 3…): 1, 2, 4, 8… s, máx 30 s, ±20 % de jitter.
Duration backoffDelay(int attempt, {Random? random}) {
  final base = min(30000, 1000 * pow(2, max(0, attempt - 1)).toInt());
  final jitter = 0.8 + (random ?? Random()).nextDouble() * 0.4;
  return Duration(milliseconds: (base * jitter).round());
}

/// Nombre estable de la identidad (usuario/taller) para filtrar las subidas pendientes.
String identityKey(MeData me) => '${me.user.id}/${me.workshop?.id}';
