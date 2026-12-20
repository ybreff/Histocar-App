import 'dart:async';

import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/features/evidence/domain/entities/upload_job.dart';
import 'package:gestiontm_mobile/features/evidence/domain/repositories/upload_ports.dart';
import 'package:gestiontm_mobile/features/evidence/domain/entities/evidence_entities.dart';
import 'package:gestiontm_mobile/features/evidence/data/mappers/evidence_mappers.dart';
import 'package:gestiontm_mobile/features/evidence/domain/repositories/capture_service.dart';
import 'package:gestiontm_mobile/features/evidence/domain/repositories/evidence_repository.dart';
import 'package:gestiontm_mobile/features/evidence/domain/repositories/upload_queue_store.dart';

class InMemoryUploadQueueStore implements UploadQueueStore {
  final Map<String, UploadJob> jobs = {};
  final _changes = StreamController<void>.broadcast();

  @override
  Future<void> put(UploadJob job) async {
    jobs[job.id] = job.copy();
    _changes.add(null);
  }

  @override
  Future<UploadJob?> get(String id) async => jobs[id]?.copy();

  @override
  Future<List<UploadJob>> all(String identity) async =>
      (jobs.values.where((j) => j.identity == identity).toList()
            ..sort((a, b) => a.createdAt.compareTo(b.createdAt)))
          .map((j) => j.copy())
          .toList();

  @override
  Future<void> delete(String id) async {
    jobs.remove(id);
    _changes.add(null);
  }

  @override
  Stream<List<UploadJob>> watch(String identity) async* {
    yield await all(identity);
    await for (final _ in _changes.stream) {
      yield await all(identity);
    }
  }
}

class FakeFiles implements FileOps {
  final Map<String, int> files = {};
  final List<String> deleted = [];

  @override
  Future<bool> exists(String path) async => files.containsKey(path);

  @override
  Future<int> length(String path) async => files[path]!;

  @override
  Future<void> delete(String path) async {
    files.remove(path);
    deleted.add(path);
  }
}

class FakeConnectivity implements ConnectivityMonitor {
  bool online = true;
  final _controller = StreamController<bool>.broadcast();

  void set(bool value) {
    online = value;
    _controller.add(value);
  }

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onlineChanges => _controller.stream;
}

class FakePreparer implements ImagePreparer {
  final List<({String path, bool convertOnly})> calls = [];
  Object? error;
  int outputSize = 400000;
  final FakeFiles files;

  FakePreparer(this.files);

  @override
  Future<PreparedFile> prepare({
    required String path,
    required String fileName,
    required String mimeType,
    required int sizeBytes,
    required bool convertOnly,
  }) async {
    calls.add((path: path, convertOnly: convertOnly));
    if (error != null) throw error!;
    final out = '$path.jpg';
    files.files[out] = outputSize;
    return PreparedFile(
      path: out,
      mimeType: 'image/jpeg',
      sizeBytes: outputSize,
      fileName: '${fileName.split('.').first}.jpg',
    );
  }
}

typedef PutHandler = Future<void> Function(
  int call,
  Map<String, String> headers,
  String url,
);

class FakeTransport implements UploadTransport {
  FakeTransport(this.handler);

  PutHandler handler;
  final List<
    ({String url, Map<String, String> headers, String path, int length})
  >
  puts = [];
  int active = 0;
  int maxActive = 0;

  @override
  Future<void> put({
    required String url,
    required Map<String, String> headers,
    required String path,
    required int length,
    required void Function(double fraction) onProgress,
  }) async {
    puts.add((url: url, headers: headers, path: path, length: length));
    active++;
    if (active > maxActive) maxActive = active;
    try {
      onProgress(0.5);
      await handler(puts.length, headers, url);
      onProgress(1);
    } finally {
      active--;
    }
  }
}

class FakeEvidenceRepository implements EvidenceRepository {
  final List<Map<String, Object?>> ticketRequests = [];
  final List<Map<String, Object?>> confirmRequests = [];
  int _n = 0;
  Duration ticketTtl = const Duration(minutes: 10);
  DateTime Function() now = DateTime.now;

  /// Falla programada de `createUploadUrl` / `confirm` (se consume).
  Object? ticketError;
  Future<EvidenceStatus> Function(int call)? onConfirm;

  @override
  Future<UploadTicket> createUploadUrl(
    String orderId, {
    required String mimeType,
    required int sizeBytes,
    required EvidenceStage stage,
    required EvidenceVisibility visibility,
    required String idempotencyKey,
    String? fileName,
  }) async {
    ticketRequests.add({
      'orderId': orderId,
      'mimeType': mimeType,
      'sizeBytes': sizeBytes,
      'stage': stage,
      'visibility': visibility,
      'key': idempotencyKey,
      'fileName': fileName,
    });
    final e = ticketError;
    if (e != null) {
      ticketError = null;
      throw e;
    }
    _n++;
    return UploadTicket(
      evidenceId: 'ev$_n',
      uploadUrl: 'http://storage.test/up/ev$_n',
      headers: {
        'Content-Type': mimeType,
        'x-goog-content-length-range': '$sizeBytes,$sizeBytes',
      },
      expiresAt: now().add(ticketTtl),
    );
  }

  @override
  Future<EvidenceStatus> confirm(
    String orderId,
    String evidenceId, {
    required String idempotencyKey,
  }) async {
    confirmRequests.add({'evidenceId': evidenceId, 'key': idempotencyKey});
    if (onConfirm != null) return onConfirm!(confirmRequests.length);
    return EvidenceStatus.processing;
  }

  @override
  Future<List<EvidenceItem>> list(String orderId) async =>
      throw UnimplementedError();

  @override
  Future<void> update(
    String evidenceId, {
    EvidenceVisibility? visibility,
    EvidenceStage? stage,
    String? caption,
    bool clearCaption = false,
  }) async => throw UnimplementedError();

  @override
  Future<void> delete(String evidenceId) async => throw UnimplementedError();

  @override
  Future<int> bulkVisibility(
    String orderId,
    List<String> ids,
    EvidenceVisibility visibility,
  ) async => throw UnimplementedError();
}

ApiException apiError(int status, String code) =>
    ApiException(status: status, code: code);

/// Cámara/galería falsas: devuelve lo que se programe.
class FakeCapture implements CaptureService {
  CapturedFile? photo;
  List<CapturedFile> gallery = [];
  Object? error;
  int cameraCalls = 0;
  int galleryCalls = 0;

  @override
  Future<CapturedFile?> takePhoto() async {
    cameraCalls++;
    if (error != null) throw error!;
    return photo;
  }

  @override
  Future<List<CapturedFile>> pickFromGallery() async {
    galleryCalls++;
    if (error != null) throw error!;
    return gallery;
  }
}

/// API de evidencias en memoria para pruebas de pantalla.
class MemoryEvidenceRepository extends FakeEvidenceRepository {
  MemoryEvidenceRepository([List<Map<String, dynamic>>? initial])
    : items = initial ?? [];

  final List<Map<String, dynamic>> items;
  final List<String> calls = [];
  Object? error;
  int listCalls = 0;

  @override
  Future<List<EvidenceItem>> list(String orderId) async {
    listCalls++;
    calls.add('list');
    if (error != null) throw error!;
    return [for (final j in items) evidenceItemFromJson(j)];
  }

  @override
  Future<void> update(
    String evidenceId, {
    EvidenceVisibility? visibility,
    EvidenceStage? stage,
    String? caption,
    bool clearCaption = false,
  }) async {
    calls.add(
      'update:$evidenceId:${visibility?.wire}:${caption ?? (clearCaption ? '<clear>' : '')}',
    );
    if (error != null) throw error!;
    final i = items.indexWhere((j) => j['id'] == evidenceId);
    if (visibility != null) items[i]['visibility'] = visibility.wire;
    if (clearCaption) items[i]['caption'] = null;
    if (caption != null) items[i]['caption'] = caption;
  }

  @override
  Future<void> delete(String evidenceId) async {
    calls.add('delete:$evidenceId');
    if (error != null) throw error!;
    items.removeWhere((j) => j['id'] == evidenceId);
  }

  @override
  Future<int> bulkVisibility(
    String orderId,
    List<String> ids,
    EvidenceVisibility visibility,
  ) async {
    calls.add('bulk:${ids.join(",")}:${visibility.wire}');
    if (error != null) throw error!;
    for (final j in items) {
      if (ids.contains(j['id'])) j['visibility'] = visibility.wire;
    }
    return ids.length;
  }
}

Map<String, dynamic> evidenceJson(
  String id, {
  String stage = 'REPAIR',
  String visibility = 'INTERNAL',
  String status = 'ACTIVE',
  String mime = 'image/jpeg',
  String by = 'u1',
  String? caption,
  String? at,
  bool thumb = true,
}) => {
  'id': id,
  'stage': stage,
  'visibility': visibility,
  'status': status,
  'caption': caption,
  'fileName': '$id.${mime == 'application/pdf' ? 'pdf' : 'jpg'}',
  'mimeType': mime,
  'sizeBytes': 1000,
  'width': 100,
  'height': 100,
  'createdAt': at ?? DateTime.now().toUtc().toIso8601String(),
  'uploadedBy': {'userId': by, 'fullName': 'Ana Pérez'},
  'previewUrl': 'http://storage.test/read/$id',
  'isThumbnail': thumb,
};
