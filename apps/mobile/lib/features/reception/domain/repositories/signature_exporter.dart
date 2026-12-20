import '../logic/signature_model.dart';

class ExportedSignature {
  const ExportedSignature({required this.path, required this.sizeBytes});

  final String path;
  final int sizeBytes;
}

/// Convierte los trazos en un PNG en disco (≤ 300 KB). Se reemplaza en las pruebas.
abstract interface class SignatureExporter {
  Future<ExportedSignature> export(Strokes strokes);

  /// Borra el archivo temporal (la firma es un dato personal: no debe quedar en el dispositivo).
  Future<void> cleanup(String path);
}
