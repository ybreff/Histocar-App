import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/documents/domain/usecases/pdf_service.dart';
import '../../features/documents/data/repositories/documents_repository_impl.dart';
import '../../features/documents/data/datasources/system_file_launcher.dart';
import '../../features/documents/domain/repositories/documents_repository.dart';
import '../../features/documents/domain/repositories/file_launcher.dart';
import 'auth_providers.dart';

final documentsRepositoryProvider = Provider<DocumentsRepository>(
  (ref) => DioDocumentsRepository(ref.watch(apiDioProvider)),
);

final fileLauncherProvider = Provider<FileLauncher>(
  (ref) => const SystemFileLauncher(),
);

final pdfServiceProvider = Provider<PdfService>(
  (ref) => PdfService(
    repository: ref.watch(documentsRepositoryProvider),
    launcher: ref.watch(fileLauncherProvider),
  ),
);
