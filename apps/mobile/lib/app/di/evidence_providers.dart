import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/evidence/domain/usecases/upload_engine.dart';
import '../../features/evidence/domain/entities/upload_job.dart';
import '../../features/evidence/domain/repositories/upload_ports.dart';
import '../../features/evidence/data/repositories/evidence_repository_impl.dart';
import '../../features/evidence/data/datasources/platform_adapters.dart';
import '../../features/evidence/data/datasources/drift_upload_queue_store.dart';
import '../../features/evidence/domain/repositories/capture_service.dart';
import '../../features/evidence/domain/repositories/evidence_repository.dart';
import '../../features/evidence/domain/repositories/upload_queue_store.dart';
import 'auth_providers.dart';
import 'core_providers.dart';
import '../../core/network/api_client.dart';

final uploadQueueStoreProvider = Provider<UploadQueueStore>(
  (ref) => DriftUploadQueueStore(ref.watch(appDatabaseProvider)),
);

final evidenceRepositoryProvider = Provider<EvidenceRepository>(
  (ref) => DioEvidenceRepository(ref.watch(apiDioProvider)),
);

final connectivityMonitorProvider = Provider<ConnectivityMonitor>(
  (ref) => ConnectivityPlusMonitor(),
);

final captureServiceProvider = Provider<CaptureService>((ref) {
  final config = ref.watch(appConfigProvider);
  return ImagePickerCaptureService(
    maxSidePx: config.imageMaxSidePx,
    quality: config.imageJpegQuality,
  );
});

final uploadTransportProvider = Provider<UploadTransport>(
  (ref) => DioUploadTransport(createUploadDio(ref.watch(appConfigProvider))),
);

final imagePreparerProvider = Provider<ImagePreparer>((ref) {
  final config = ref.watch(appConfigProvider);
  return FlutterImagePreparer(
    maxSidePx: config.imageMaxSidePx,
    quality: config.imageJpegQuality,
  );
});

final fileOpsProvider = Provider<FileOps>((ref) => const DartFileOps());

/// Motor de subida: vive mientras viva la app y solo procesa la identidad (usuario/taller) actual.
final uploadEngineProvider = Provider<UploadEngine>((ref) {
  final connectivity = ref.watch(connectivityMonitorProvider);
  final engine = UploadEngine(
    store: ref.watch(uploadQueueStoreProvider),
    api: ref.watch(evidenceRepositoryProvider),
    transport: ref.watch(uploadTransportProvider),
    preparer: ref.watch(imagePreparerProvider),
    connectivity: connectivity,
    files: ref.watch(fileOpsProvider),
    identity: () => ref.read(sessionIdentityProvider),
  );
  // Al volver la red, retomar lo pendiente.
  final sub = connectivity.onlineChanges
      .where((online) => online)
      .listen((_) => engine.resume());
  ref.onDispose(() {
    sub.cancel();
    engine.dispose();
  });
  return engine;
});

/// Subidas pendientes del usuario/taller actual (todas o de una orden).
final uploadJobsProvider = StreamProvider.autoDispose
    .family<List<UploadJob>, String?>((ref, orderId) {
      final identity = ref.watch(sessionIdentityProvider);
      if (identity == null) return Stream.value(const []);
      return ref
          .watch(uploadQueueStoreProvider)
          .watch(identity)
          .map(
            (jobs) => orderId == null
                ? jobs
                : jobs.where((j) => j.orderId == orderId).toList(),
          );
    });
