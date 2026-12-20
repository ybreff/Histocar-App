import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/logic/signature_model.dart';
import '../../domain/repositories/signature_exporter.dart';

class FileSignatureExporter implements SignatureExporter {
  const FileSignatureExporter();

  @override
  Future<ExportedSignature> export(Strokes strokes) async {
    final bytes = await shrinkUntilFits((w) => renderSignaturePng(strokes, w));
    final dir = await getTemporaryDirectory();
    final file = File(
      p.join(dir.path, 'firma-${DateTime.now().microsecondsSinceEpoch}.png'),
    );
    await file.writeAsBytes(bytes, flush: true);
    return ExportedSignature(path: file.path, sizeBytes: bytes.length);
  }

  @override
  Future<void> cleanup(String path) async {
    final f = File(path);
    if (await f.exists()) await f.delete();
  }
}
