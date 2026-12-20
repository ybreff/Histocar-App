import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/reception/domain/repositories/reception_draft_store.dart';
import '../../features/reception/data/repositories/reception_repository_impl.dart';
import '../../features/reception/data/datasources/file_signature_exporter.dart';
import '../../features/reception/domain/usecases/reception_signer.dart';
import '../../features/reception/data/datasources/drift_reception_draft_store.dart';
import '../../features/reception/domain/repositories/reception_repository.dart';
import '../../features/reception/domain/repositories/signature_exporter.dart';
import 'auth_providers.dart';
import 'core_providers.dart';
import 'evidence_providers.dart';

final receptionRepositoryProvider = Provider<ReceptionRepository>(
  (ref) => DioReceptionRepository(ref.watch(apiDioProvider)),
);

final receptionDraftStoreProvider = Provider<ReceptionDraftStore>(
  (ref) => DriftReceptionDraftStore(ref.watch(appDatabaseProvider)),
);

final signatureExporterProvider = Provider<SignatureExporter>(
  (ref) => const FileSignatureExporter(),
);

final receptionSignerProvider = Provider<ReceptionSigner>(
  (ref) => ReceptionSigner(
    api: ref.watch(receptionRepositoryProvider),
    transport: ref.watch(uploadTransportProvider),
  ),
);
