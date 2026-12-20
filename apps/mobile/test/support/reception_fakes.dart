import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/features/reception/domain/repositories/reception_draft_store.dart';
import 'package:gestiontm_mobile/features/reception/domain/entities/reception_draft.dart';
import 'package:gestiontm_mobile/features/reception/domain/entities/reception_model.dart';
import 'package:gestiontm_mobile/features/reception/domain/logic/signature_model.dart';
import 'package:gestiontm_mobile/features/reception/data/mappers/reception_mappers.dart';
import 'package:gestiontm_mobile/features/reception/domain/entities/reception_results.dart';
import 'package:gestiontm_mobile/features/reception/domain/repositories/signature_exporter.dart';
import 'package:gestiontm_mobile/features/reception/domain/repositories/reception_repository.dart';

Map<String, dynamic> receptionJson({
  bool exists = true,
  int version = 1,
  int? mileage = 120000,
  int? fuel = 4,
  List<Map<String, dynamic>>? checklist,
  List<Map<String, dynamic>>? damages,
  String? belongings,
  bool signed = false,
  String? signedByName,
}) => {
  'exists': exists,
  'workOrderId': 'order-2',
  'version': exists ? version : 0,
  'checklistVersion': 1,
  'mileage': exists ? mileage : null,
  'fuelLevel': exists ? fuel : null,
  'checklist': exists
      ? (checklist ??
            [
              {'key': 'luces', 'state': 'OK'},
            ])
      : [],
  'damages': exists ? (damages ?? []) : [],
  'belongings': exists ? belongings : null,
  'signed': signed,
  'signedAt': signed ? '2026-12-05T15:00:00.000Z' : null,
  'signedByName': signed ? (signedByName ?? 'Juan Gómez') : null,
  'signatureUrl': signed ? 'http://storage.test/sig' : null,
  'signatureSha256': null,
  'contentHash': signed
      ? 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90'
      : null,
  'createdAt': exists ? '2026-12-05T14:00:00.000Z' : null,
  'updatedAt': exists ? '2026-12-05T14:00:00.000Z' : null,
};

/// API de recepción en memoria: las escrituras exitosas modifican la recepción y la versión.
class FakeReceptionRepository implements ReceptionRepository {
  FakeReceptionRepository([Map<String, dynamic>? initial])
    : live = initial ?? receptionJson(exists: false);

  Map<String, dynamic> live;
  final List<Map<String, Object?>> calls = [];
  Object? nextError;
  Object? nextSignError;
  Object? nextTicketError;
  List<String> nextWarnings = const [];
  int getCalls = 0;

  void _fail([bool sign = false]) {
    final e = sign ? nextSignError : nextError;
    if (e != null) {
      if (sign) {
        nextSignError = null;
      } else {
        nextError = null;
      }
      throw e;
    }
  }

  @override
  Future<Reception> get(String orderId) async {
    getCalls++;
    calls.add({'op': 'get'});
    return receptionFromJson(live);
  }

  @override
  Future<SaveResult> save(
    String orderId, {
    required int version,
    required ReceptionDraft draft,
  }) async {
    calls.add({'op': 'save', 'version': version, 'body': draft.toRequest()});
    _fail();
    final body = draft.toRequest();
    live = {
      ...live,
      'exists': true,
      'version': (live['version'] as int) + 1,
      'mileage': body['mileage'],
      'fuelLevel': body['fuelLevel'],
      'checklist': body['checklist'],
      'damages': body['damages'],
      'belongings': body['belongings'],
    };
    return SaveResult(
      reception: receptionFromJson(live),
      warnings: nextWarnings,
    );
  }

  @override
  Future<SignatureUploadTicket> signatureUploadUrl(
    String orderId, {
    required int sizeBytes,
    required String idempotencyKey,
  }) async {
    calls.add({'op': 'ticket', 'size': sizeBytes, 'key': idempotencyKey});
    final e = nextTicketError;
    if (e != null) {
      nextTicketError = null;
      throw e;
    }
    return SignatureUploadTicket(
      uploadUrl: 'http://storage.test/sig-up/${calls.length}',
      headers: {
        'Content-Type': 'image/png',
        'x-goog-content-length-range': '$sizeBytes,$sizeBytes',
      },
      expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    );
  }

  @override
  Future<Reception> sign(
    String orderId, {
    required int version,
    required String signedByName,
  }) async {
    calls.add({'op': 'sign', 'version': version, 'name': signedByName});
    _fail(true);
    live = {
      ...live,
      'version': (live['version'] as int) + 1,
      'signed': true,
      'signedAt': '2026-12-05T15:00:00.000Z',
      'signedByName': signedByName.trim(),
      'signatureUrl': 'http://storage.test/sig',
      'contentHash':
          'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90',
    };
    return receptionFromJson(live);
  }
}

ApiException recError(int status, String code) =>
    ApiException(status: status, code: code);

/// Almacén de borradores en memoria (las pruebas de pantalla no usan SQLite).
class InMemoryReceptionDraftStore implements ReceptionDraftStore {
  final Map<String, StoredReceptionDraft> drafts = {};
  int saves = 0;

  String _k(String identity, String orderId) => '$identity|$orderId';

  @override
  Future<StoredReceptionDraft?> load(String identity, String orderId) async =>
      drafts[_k(identity, orderId)];

  @override
  Future<void> save(
    String identity,
    String orderId,
    StoredReceptionDraft draft,
  ) async {
    saves++;
    drafts[_k(identity, orderId)] = draft;
  }

  @override
  Future<void> delete(String identity, String orderId) async {
    drafts.remove(_k(identity, orderId));
  }
}

/// Exportador falso: no dibuja ni escribe; registra los trazos recibidos.
class FakeSignatureExporter implements SignatureExporter {
  final List<Strokes> exported = [];
  final List<String> cleaned = [];
  Object? error;
  int sizeBytes = 4321;

  @override
  Future<ExportedSignature> export(Strokes strokes) async {
    if (error != null) throw error!;
    exported.add(strokes);
    return ExportedSignature(
      path: '/tmp/firma-${exported.length}.png',
      sizeBytes: sizeBytes,
    );
  }

  @override
  Future<void> cleanup(String path) async => cleaned.add(path);
}
