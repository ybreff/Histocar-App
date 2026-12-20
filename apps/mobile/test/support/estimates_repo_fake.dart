import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/money.dart';
import 'package:gestiontm_mobile/features/estimates/domain/entities/estimate_entities.dart';

import 'estimate_fakes.dart';

import 'package:gestiontm_mobile/features/estimates/data/mappers/estimate_mappers.dart';
import 'package:gestiontm_mobile/features/estimates/domain/repositories/estimates_repository.dart';

/// Presupuestos en memoria: crear/guardar/enviar/decidir cambian el estado y `rowVersion` como el
/// servidor (con los totales que se le indiquen o los del cuerpo recibido).
class FakeEstimatesRepository implements EstimatesRepository {
  FakeEstimatesRepository([List<Map<String, dynamic>>? initial])
    : estimates = initial ?? [];

  final List<Map<String, dynamic>> estimates;
  final List<String> calls = [];
  final List<Map<String, Object?>> updates = [];
  final List<Map<String, Object?>> creates = [];
  final List<Map<String, Object?>> decisions = [];
  Object? nextError;
  bool orderMoves = true;
  int _n = 10;

  void _fail() {
    final e = nextError;
    if (e != null) {
      nextError = null;
      throw e;
    }
  }

  Map<String, dynamic> _byId(String id) =>
      estimates.firstWhere((e) => e['id'] == id);

  @override
  Future<List<EstimateSummary>> list(String orderId) async {
    calls.add('list');
    _fail();
    final rows = [...estimates]
      ..sort((a, b) => (b['version'] as int).compareTo(a['version'] as int));
    return [for (final e in rows) estimateSummaryFromJson(e)];
  }

  @override
  Future<Estimate> get(String id) async {
    calls.add('get:$id');
    _fail();
    return estimateFromJson(_byId(id));
  }

  @override
  Future<Estimate> create(
    String orderId, {
    required String idempotencyKey,
    Currency? currency,
    String? copyFromEstimateId,
    bool fromWorkOrderItems = false,
  }) async {
    creates.add({
      'currency': currency?.code,
      'copy': copyFromEstimateId,
      'fromItems': fromWorkOrderItems,
      'key': idempotencyKey,
    });
    _fail();
    if (estimates.any((e) => e['status'] == 'DRAFT')) {
      throw const ApiException(status: 409, code: 'ESTIMATE_DRAFT_EXISTS');
    }
    final source = copyFromEstimateId == null
        ? null
        : _byId(copyFromEstimateId);
    final id = 'e${++_n}';
    final json = estimateJson(
      id: id,
      number: 100 + _n,
      version: estimates.length + 1,
      items: fromWorkOrderItems
          ? [
              estimateItemJson(
                id: 'w1',
                description: 'Cambio de rótula',
                unitPrice: 0,
                lineTotal: 0,
              ),
            ]
          : (source == null
                ? <Map<String, dynamic>>[]
                : [...(source['items'] as List).cast<Map<String, dynamic>>()]),
      total: source == null ? 0 : source['total'] as num,
      subtotal: source == null ? 0 : source['subtotal'] as num,
      taxTotal: source == null ? 0 : source['taxTotal'] as num,
    );
    estimates.add(json);
    return estimateFromJson(json);
  }

  @override
  Future<Estimate> update(
    String id, {
    required int rowVersion,
    required Map<String, Object?> body,
  }) async {
    updates.add({'id': id, 'rowVersion': rowVersion, 'body': body});
    _fail();
    final e = _byId(id);
    if (e['rowVersion'] != rowVersion) {
      throw const ApiException(status: 412, code: 'PRECONDITION_FAILED');
    }
    e
      ..['currency'] = body['currency']
      ..['validUntil'] = body['validUntil']
      ..['notes'] = body['notes']
      ..['rowVersion'] = rowVersion + 1
      ..['items'] = [
        for (final i in (body['items'] as List).cast<Map<String, Object?>>())
          estimateItemJson(
            kind: i['kind'] as String,
            description: i['description'] as String,
            quantity: i['quantity'] as num,
            unitPrice: i['unitPrice'] as num,
            discountPct: i['discountPct'] as num,
            taxRate: i['taxRate'] as num,
          ),
      ];
    return estimateFromJson(e);
  }

  @override
  Future<void> delete(String id, {required int rowVersion}) async {
    calls.add('delete:$id:$rowVersion');
    _fail();
    estimates.removeWhere((e) => e['id'] == id);
  }

  @override
  Future<SendResult> send(String id, {required int rowVersion}) async {
    calls.add('send:$id:$rowVersion');
    _fail();
    final e = _byId(id);
    e
      ..['status'] = 'SENT'
      ..['sentAt'] = '2026-12-05T16:00:00.000Z'
      ..['contentHash'] =
          'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90'
      ..['rowVersion'] = rowVersion + 1;
    for (final other in estimates) {
      if (other['id'] != id && other['status'] == 'SENT') {
        other['status'] = 'SUPERSEDED';
      }
    }
    return SendResult(
      estimate: estimateFromJson(e),
      orderStatusChanged: orderMoves,
      orderNotMovedMessage: orderMoves ? null : 'La orden está en Recibida.',
    );
  }

  @override
  Future<DecideResult> decide(
    String id, {
    required bool approved,
    required DecisionChannel channel,
    required String decidedByName,
    required String idempotencyKey,
    String? reason,
  }) async {
    decisions.add({
      'id': id,
      'approved': approved,
      'channel': channel.wire,
      'name': decidedByName,
      'reason': reason,
      'key': idempotencyKey,
    });
    _fail();
    final e = _byId(id);
    e
      ..['status'] = approved ? 'APPROVED' : 'REJECTED'
      ..['decision'] = {
        'id': 'd1',
        'decision': approved ? 'APPROVED' : 'REJECTED',
        'channel': channel.wire,
        'decidedByName': decidedByName,
        'reason': reason,
        'acceptedTotal': e['total'],
        'acceptedCurrency': e['currency'],
        'decidedAt': '2026-12-05T17:00:00.000Z',
      };
    return DecideResult(
      estimate: estimateFromJson(e),
      copiedItems: approved ? (e['items'] as List).length : 0,
    );
  }
}
