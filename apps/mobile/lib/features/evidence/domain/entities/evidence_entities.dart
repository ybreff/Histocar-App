/// Etapa de la evidencia (`evidenceStageSchema`).
enum EvidenceStage {
  reception('RECEPTION', 'Recepción'),
  diagnosis('DIAGNOSIS', 'Diagnóstico'),
  repair('REPAIR', 'Reparación'),
  finalStage('FINAL', 'Final'),
  document('DOCUMENT', 'Documentos');

  const EvidenceStage(this.wire, this.label);

  final String wire;
  final String label;

  /// Etapas que se pueden elegir al sacar una foto (DOCUMENT es solo para PDF).
  static const capture = [reception, diagnosis, repair, finalStage];

  static EvidenceStage parse(String? wire) =>
      values.firstWhere((s) => s.wire == wire, orElse: () => repair);
}

enum EvidenceVisibility {
  internal('INTERNAL', 'Interna'),
  shared('SHARED', 'Visible para el cliente');

  const EvidenceVisibility(this.wire, this.label);

  final String wire;
  final String label;

  static EvidenceVisibility parse(String? wire) =>
      values.firstWhere((v) => v.wire == wire, orElse: () => internal);
}

enum EvidenceStatus {
  pendingUpload('PENDING_UPLOAD'),
  processing('PROCESSING'),
  active('ACTIVE'),
  rejected('REJECTED'),
  deleted('DELETED');

  const EvidenceStatus(this.wire);

  final String wire;

  static EvidenceStatus parse(String? wire) =>
      values.firstWhere((s) => s.wire == wire, orElse: () => active);
}

const pdfMime = 'application/pdf';

/// Tipos aceptados por la API (`EVIDENCE_MIME_TYPES`).
const imageMimes = [
  'image/jpeg',
  'image/png',
  'image/webp',
  'image/heic',
  'image/heif',
];

bool isImageMime(String mime) => imageMimes.contains(mime);

/// ADR-015: imágenes ≤ 15 MB, PDF ≤ 10 MB.
const maxImageBytes = 15 * 1024 * 1024;
const maxPdfBytes = 10 * 1024 * 1024;

int maxBytesFor(String mime) => mime == pdfMime ? maxPdfBytes : maxImageBytes;

class EvidenceItem {
  const EvidenceItem({
    required this.id,
    required this.stage,
    required this.visibility,
    required this.status,
    required this.caption,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.createdAt,
    required this.uploadedByUserId,
    required this.uploadedByName,
    required this.previewUrl,
    required this.isThumbnail,
  });

  final String id;
  final EvidenceStage stage;
  final EvidenceVisibility visibility;
  final EvidenceStatus status;
  final String? caption;
  final String? fileName;
  final String? mimeType;
  final int? sizeBytes;
  final String createdAt;
  final String uploadedByUserId;
  final String? uploadedByName;

  /// URL firmada de lectura (10 min): la miniatura si existe; si no, el original.
  final String previewUrl;
  final bool isThumbnail;

  bool get isPdf => mimeType == pdfMime;
  bool get isProcessing => status == EvidenceStatus.processing;
  bool get isRejected => status == EvidenceStatus.rejected;

  /// HEIC/HEIF: la API lo acepta, pero no genera miniatura y no se puede compartir con el cliente.
  bool get isHeic => mimeType == 'image/heic' || mimeType == 'image/heif';

  EvidenceItem copyWith({
    EvidenceVisibility? visibility,
    EvidenceStage? stage,
    String? Function()? caption,
  }) => EvidenceItem(
    id: id,
    stage: stage ?? this.stage,
    visibility: visibility ?? this.visibility,
    status: status,
    caption: caption != null ? caption() : this.caption,
    fileName: fileName,
    mimeType: mimeType,
    sizeBytes: sizeBytes,
    createdAt: createdAt,
    uploadedByUserId: uploadedByUserId,
    uploadedByName: uploadedByName,
    previewUrl: previewUrl,
    isThumbnail: isThumbnail,
  );
}

/// Respuesta de `POST .../evidence/upload-url`.
class UploadTicket {
  const UploadTicket({
    required this.evidenceId,
    required this.uploadUrl,
    required this.headers,
    required this.expiresAt,
  });

  final String evidenceId;
  final String uploadUrl;

  /// Headers OBLIGATORIOS del PUT: forman parte de la firma.
  final Map<String, String> headers;
  final DateTime expiresAt;

  bool isExpired(
    DateTime now, {
    Duration margin = const Duration(seconds: 15),
  }) => !now.isBefore(expiresAt.subtract(margin));
}
