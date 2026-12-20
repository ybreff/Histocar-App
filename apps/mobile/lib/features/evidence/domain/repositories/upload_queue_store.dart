import '../entities/upload_job.dart';

/// Persistencia de la cola. Implementaciones: drift (app) y memoria (pruebas).
abstract interface class UploadQueueStore {
  /// Inserta o reemplaza.
  Future<void> put(UploadJob job);
  Future<UploadJob?> get(String id);

  /// Trabajos de [identity], del más antiguo al más nuevo.
  Future<List<UploadJob>> all(String identity);
  Future<void> delete(String id);
  Stream<List<UploadJob>> watch(String identity);
}
