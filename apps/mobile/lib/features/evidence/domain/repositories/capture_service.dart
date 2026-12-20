/// Archivo elegido o fotografiado, ya copiado a un lugar persistente de la app.
class CapturedFile {
  const CapturedFile({
    required this.path,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
  });

  final String path;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
}

/// Cámara y galería. Copia lo elegido al directorio propio de la app: lo que devuelve el selector
/// vive en una caché que el sistema puede borrar antes de que termine la subida.
abstract interface class CaptureService {
  /// Una foto con la cámara; `null` si el usuario cancela.
  Future<CapturedFile?> takePhoto();

  /// Varias fotos de la galería.
  Future<List<CapturedFile>> pickFromGallery();
}
