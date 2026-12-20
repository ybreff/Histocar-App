import 'dart:io';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/logic/evidence_rules.dart';
import '../../domain/repositories/upload_ports.dart';
import '../../domain/repositories/capture_service.dart';

/// `PUT` directo al almacenamiento (GCS) con la URL y los headers EXACTOS del ticket.
class DioUploadTransport implements UploadTransport {
  DioUploadTransport([Dio? dio])
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              sendTimeout: const Duration(minutes: 3),
              receiveTimeout: const Duration(seconds: 30),
            ),
          );

  final Dio _dio;

  @override
  Future<void> put({
    required String url,
    required Map<String, String> headers,
    required String path,
    required int length,
    required void Function(double fraction) onProgress,
  }) async {
    try {
      await _dio.put<void>(
        url,
        data: File(path).openRead(),
        options: Options(
          headers: {...headers, Headers.contentLengthHeader: length},
          responseType: ResponseType.plain,
        ),
        onSendProgress: (sent, total) =>
            onProgress(total > 0 ? sent / total : 0),
      );
    } on DioException catch (e) {
      throw mapTransportError(e);
    }
  }
}

/// Traduce un error de Dio al motivo que entiende el motor.
UploadTransportException mapTransportError(DioException e) {
  final status = e.response?.statusCode;
  if (status == null) {
    return const UploadTransportException(TransportFailure.network);
  }
  if (status == 403) {
    return UploadTransportException(TransportFailure.expired, status);
  }
  if (status >= 500 || status == 408 || status == 429) {
    return UploadTransportException(TransportFailure.server, status);
  }
  return UploadTransportException(TransportFailure.rejected, status);
}

class DartFileOps implements FileOps {
  const DartFileOps();

  @override
  Future<bool> exists(String path) => File(path).exists();

  @override
  Future<int> length(String path) => File(path).length();

  @override
  Future<void> delete(String path) async {
    final f = File(path);
    if (await f.exists()) {
      await f.delete();
    }
  }
}

class ConnectivityPlusMonitor implements ConnectivityMonitor {
  ConnectivityPlusMonitor([Connectivity? connectivity])
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  static bool _online(List<ConnectivityResult> r) =>
      r.any((x) => x != ConnectivityResult.none);

  @override
  Future<bool> isOnline() async =>
      _online(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get onlineChanges =>
      _connectivity.onConnectivityChanged.map(_online).distinct();
}

/// Red de seguridad para lo que `image_picker` no dejó en JPEG liviano (p. ej. HEIC de una galería
/// de Android): convierte a JPEG q80. La reducción de tamaño principal ya la hace `image_picker`
/// (`maxWidth/maxHeight` = 2560), así que acá no se re-escala de forma agresiva.
class FlutterImagePreparer implements ImagePreparer {
  const FlutterImagePreparer({
    this.maxSidePx = maxImageSidePx,
    this.quality = jpegQuality,
  });

  final int maxSidePx;
  final int quality;

  @override
  Future<PreparedFile> prepare({
    required String path,
    required String fileName,
    required String mimeType,
    required int sizeBytes,
    required bool convertOnly,
  }) async {
    final base = p.basenameWithoutExtension(path);
    final out = p.join(p.dirname(path), '$base-p.jpg');
    final result = await FlutterImageCompress.compressAndGetFile(
      path,
      out,
      minWidth: maxSidePx,
      minHeight: maxSidePx,
      quality: quality,
      format: CompressFormat.jpeg,
      keepExif: false,
      autoCorrectionAngle: true,
    );
    if (result == null) throw StateError('No se pudo convertir la imagen');
    return PreparedFile(
      path: result.path,
      mimeType: 'image/jpeg',
      sizeBytes: await File(result.path).length(),
      fileName: '${p.basenameWithoutExtension(fileName)}.jpg',
    );
  }
}

class ImagePickerCaptureService implements CaptureService {
  ImagePickerCaptureService({
    ImagePicker? picker,
    this.maxSidePx = maxImageSidePx,
    this.quality = jpegQuality,
  }) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;
  final int maxSidePx;
  final int quality;
  final _random = Random();

  @override
  Future<CapturedFile?> takePhoto() async {
    final x = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: maxSidePx.toDouble(),
      maxHeight: maxSidePx.toDouble(),
      imageQuality: quality,
    );
    return x == null ? null : _persist(x);
  }

  @override
  Future<List<CapturedFile>> pickFromGallery() async {
    final xs = await _picker.pickMultiImage(
      maxWidth: maxSidePx.toDouble(),
      maxHeight: maxSidePx.toDouble(),
      imageQuality: quality,
    );
    return [for (final x in xs) await _persist(x)];
  }

  Future<CapturedFile> _persist(XFile x) async {
    final dir = Directory(
      p.join((await getApplicationSupportDirectory()).path, 'uploads'),
    );
    await dir.create(recursive: true);
    final original = x.name.isNotEmpty ? x.name : p.basename(x.path);
    final ext = p.extension(original).toLowerCase();
    final mime = mimeFromFileName(original) ?? x.mimeType ?? 'image/jpeg';
    final dest = p.join(
      dir.path,
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_random.nextInt(1 << 20).toRadixString(36)}${ext.isEmpty ? '.jpg' : ext}',
    );
    await File(x.path).copy(dest);
    return CapturedFile(
      path: dest,
      fileName: original,
      mimeType: mime,
      sizeBytes: await File(dest).length(),
    );
  }
}
