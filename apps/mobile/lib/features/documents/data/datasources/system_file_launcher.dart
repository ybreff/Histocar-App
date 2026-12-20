import 'dart:io';
import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/repositories/file_launcher.dart';

class SystemFileLauncher implements FileLauncher {
  const SystemFileLauncher();

  @override
  Future<String> saveTemp(String name, Uint8List bytes) async {
    final dir = Directory(p.join((await getTemporaryDirectory()).path, 'pdf'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  @override
  Future<void> open(String path) async {
    final r = await OpenFilex.open(path, type: 'application/pdf');
    if (r.type != ResultType.done) {
      throw StateError(r.message);
    }
  }

  @override
  Future<void> shareFile(String path, {String? subject, String? text}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: 'application/pdf')],
        subject: subject,
        text: text,
      ),
    );
  }

  @override
  Future<void> shareText(String text, {String? subject}) async {
    await SharePlus.instance.share(ShareParams(text: text, subject: subject));
  }

  @override
  Future<bool> openUrl(String url) async {
    try {
      return await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }
}
