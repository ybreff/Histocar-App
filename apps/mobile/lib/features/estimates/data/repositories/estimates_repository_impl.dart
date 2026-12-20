import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../../../domain/money.dart';
import '../../domain/entities/estimate_entities.dart';
import '../mappers/estimate_mappers.dart';
import '../../domain/repositories/estimates_repository.dart';

class DioEstimatesRepository implements EstimatesRepository {
  DioEstimatesRepository(this._dio);

  final Dio _dio;

  @override
  Future<List<EstimateSummary>> list(String orderId) async {
    final json = await _call(
      () => _dio.get<Map<String, dynamic>>('/work-orders/$orderId/estimates'),
    );
    return [
      for (final e in json['items'] as List)
        estimateSummaryFromJson(e as Map<String, dynamic>),
    ];
  }

  @override
  Future<Estimate> get(String id) async => estimateFromJson(
    await _call(() => _dio.get<Map<String, dynamic>>('/estimates/$id')),
  );

  @override
  Future<Estimate> create(
    String orderId, {
    required String idempotencyKey,
    Currency? currency,
    String? copyFromEstimateId,
    bool fromWorkOrderItems = false,
  }) async => estimateFromJson(
    await _call(
      () => _dio.post<Map<String, dynamic>>(
        '/work-orders/$orderId/estimates',
        data: {
          'currency': ?currency?.code,
          'copyFromEstimateId': ?copyFromEstimateId,
          if (fromWorkOrderItems) 'fromWorkOrderItems': true,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      ),
    ),
  );

  @override
  Future<Estimate> update(
    String id, {
    required int rowVersion,
    required Map<String, Object?> body,
  }) async => estimateFromJson(
    await _call(
      () => _dio.put<Map<String, dynamic>>(
        '/estimates/$id',
        data: body,
        options: Options(headers: {'If-Match': '$rowVersion'}),
      ),
    ),
  );

  @override
  Future<void> delete(String id, {required int rowVersion}) async {
    await _call(
      () => _dio.delete<Map<String, dynamic>>(
        '/estimates/$id',
        options: Options(headers: {'If-Match': '$rowVersion'}),
      ),
    );
  }

  @override
  Future<SendResult> send(String id, {required int rowVersion}) async =>
      sendResultFromJson(
        await _call(
          () => _dio.post<Map<String, dynamic>>(
            '/estimates/$id/send',
            options: Options(headers: {'If-Match': '$rowVersion'}),
          ),
        ),
      );

  @override
  Future<DecideResult> decide(
    String id, {
    required bool approved,
    required DecisionChannel channel,
    required String decidedByName,
    required String idempotencyKey,
    String? reason,
  }) async => decideResultFromJson(
    await _call(
      () => _dio.post<Map<String, dynamic>>(
        '/estimates/$id/decision',
        data: {
          'decision': approved ? 'APPROVED' : 'REJECTED',
          'channel': channel.wire,
          'decidedByName': decidedByName.trim(),
          if (reason != null && reason.trim().isNotEmpty)
            'reason': reason.trim(),
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      ),
    ),
  );

  Future<Map<String, dynamic>> _call(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) async {
    try {
      return (await request()).data ?? const {};
    } catch (e) {
      throw mapDioError(e);
    }
  }
}
