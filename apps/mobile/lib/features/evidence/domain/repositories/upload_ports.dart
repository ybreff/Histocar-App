/// Puertos del motor de subida (se reemplazan por falsos en las pruebas).
library;

import '../entities/evidence_entities.dart';

enum TransportFailure {
  /// Sin conexión, timeout o corte.
  network,

  /// 403: la URL firmada venció (o la firma no coincide). Pedir otra.
  expired,

  /// 4xx que no es 403: el almacenamiento rechazó el archivo. No reintentar.
  rejected,

  /// 5xx del almacenamiento: reintentar con espera.
  server,
}

class UploadTransportException implements Exception {
  const UploadTransportException(this.kind, [this.status]);

  final TransportFailure kind;
  final int? status;

  @override
  String toString() => 'UploadTransportException($kind, $status)';
}

/// `PUT` directo al almacenamiento con la URL y los headers EXACTOS del ticket.
abstract interface class UploadTransport {
  Future<void> put({
    required String url,
    required Map<String, String> headers,
    required String path,
    required int length,
    required void Function(double fraction) onProgress,
  });
}

class PreparedFile {
  const PreparedFile({
    required this.path,
    required this.mimeType,
    required this.sizeBytes,
    required this.fileName,
  });

  final String path;
  final String mimeType;
  final int sizeBytes;
  final String fileName;
}

/// Compresión / conversión a JPEG antes de subir.
abstract interface class ImagePreparer {
  /// Devuelve el archivo a subir. [compress] = reducir a 2560 px JPEG q80; si no, convertir a JPEG
  /// sin reducir tamaño de forma agresiva. Lanza si no puede decodificar la imagen.
  Future<PreparedFile> prepare({
    required String path,
    required String fileName,
    required String mimeType,
    required int sizeBytes,
    required bool convertOnly,
  });
}

abstract interface class ConnectivityMonitor {
  Future<bool> isOnline();

  /// Emite cada cambio de conectividad (true = hay red).
  Stream<bool> get onlineChanges;
}

abstract interface class FileOps {
  Future<bool> exists(String path);
  Future<int> length(String path);
  Future<void> delete(String path);
}

/// Una subida terminada: la galería de esa orden debe refrescarse.
class UploadCompleted {
  const UploadCompleted({required this.orderId, required this.evidenceId});

  final String orderId;
  final String evidenceId;
}

/// Entrada para encolar una subida.
class EnqueueRequest {
  const EnqueueRequest({
    required this.orderId,
    required this.path,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.stage,
    required this.visibility,
  });

  final String orderId;
  final String path;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final EvidenceStage stage;
  final EvidenceVisibility visibility;
}
