import 'evidence_entities.dart';

/// Estado de una subida pendiente. Al terminar bien el trabajo se elimina (no hay `done`).
enum UploadJobStatus {
  queued,
  preparing,
  uploading,
  confirming,

  /// Error permanente (o reintentos agotados): espera "Reintentar" o "Descartar" del usuario.
  failed,
}

/// Una foto/PDF en camino al servidor. Se persiste: sobrevive al cierre de la app.
class UploadJob {
  UploadJob({
    required this.id,
    required this.identity,
    required this.orderId,
    required this.path,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.stage,
    required this.visibility,
    required this.createdAt,
    this.status = UploadJobStatus.queued,
    this.attempts = 0,
    this.urlAttempt = 1,
    this.prepared = false,
    this.evidenceId,
    this.uploadUrl,
    this.headers,
    this.expiresAt,
    this.errorCode,
    this.errorMessage,
  });

  final String id;

  /// `usuario/taller` dueño de la subida: solo esa identidad la procesa.
  final String identity;
  final String orderId;

  /// Archivo local (copia propia de la app, ya preparado cuando [prepared] es true).
  String path;
  String fileName;
  String mimeType;
  int sizeBytes;
  EvidenceStage stage;
  EvidenceVisibility visibility;
  final DateTime createdAt;

  UploadJobStatus status;

  /// Intentos fallidos transitorios (la falta de red no cuenta).
  int attempts;

  /// Número de URL firmada pedida: forma la `Idempotency-Key` (una URL nueva = clave nueva).
  int urlAttempt;
  bool prepared;

  String? evidenceId;
  String? uploadUrl;
  Map<String, String>? headers;
  DateTime? expiresAt;

  String? errorCode;
  String? errorMessage;

  bool get isFailed => status == UploadJobStatus.failed;
  bool get isActive => !isFailed;

  bool get hasTicket =>
      uploadUrl != null && headers != null && expiresAt != null;

  String get urlKey => 'ev-$id-u$urlAttempt';
  String confirmKey(String evidenceId) => 'ev-$id-c-$evidenceId';

  void clearTicket() {
    uploadUrl = null;
    headers = null;
    expiresAt = null;
  }

  UploadJob copy() => UploadJob(
    id: id,
    identity: identity,
    orderId: orderId,
    path: path,
    fileName: fileName,
    mimeType: mimeType,
    sizeBytes: sizeBytes,
    stage: stage,
    visibility: visibility,
    createdAt: createdAt,
    status: status,
    attempts: attempts,
    urlAttempt: urlAttempt,
    prepared: prepared,
    evidenceId: evidenceId,
    uploadUrl: uploadUrl,
    headers: headers == null ? null : Map.of(headers!),
    expiresAt: expiresAt,
    errorCode: errorCode,
    errorMessage: errorMessage,
  );
}
