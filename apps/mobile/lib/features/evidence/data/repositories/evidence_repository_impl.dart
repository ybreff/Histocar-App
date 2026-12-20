import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../domain/entities/evidence_entities.dart';
import '../mappers/evidence_mappers.dart';
import '../../domain/repositories/evidence_repository.dart';

class DioEvidenceRepository implements EvidenceRepository {
  DioEvidenceRepository(this._dio);

  final Dio _dio;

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
    final json = await _call<Map<String, dynamic>>(
      () => _dio.post<Map<String, dynamic>>(
        '/work-orders/$orderId/evidence/upload-url',
        data: {
          'fileName': ?fileName,
          'mimeType': mimeType,
          'sizeBytes': sizeBytes,
          'stage': stage.wire,
          'visibility': visibility.wire,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      ),
    );
    return uploadTicketFromJson(json);
  }

  @override
  Future<EvidenceStatus> confirm(
    String orderId,
    String evidenceId, {
    required String idempotencyKey,
  }) async {
    final json = await _call<Map<String, dynamic>>(
      () => _dio.post<Map<String, dynamic>>(
        '/work-orders/$orderId/evidence/$evidenceId/confirm',
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      ),
    );
    return EvidenceStatus.parse(json['status'] as String?);
  }

  @override
  Future<List<EvidenceItem>> list(String orderId) async {
    final json = await _call<Map<String, dynamic>>(
      () => _dio.get<Map<String, dynamic>>('/work-orders/$orderId/evidence'),
    );
    return [
      for (final i in json['items'] as List)
        evidenceItemFromJson(i as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> update(
    String evidenceId, {
    EvidenceVisibility? visibility,
    EvidenceStage? stage,
    String? caption,
    bool clearCaption = false,
  }) async {
    await _call<dynamic>(
      () => _dio.patch<dynamic>(
        '/evidence/$evidenceId',
        data: {
          'visibility': ?visibility?.wire,
          'stage': ?stage?.wire,
          if (clearCaption) 'caption': null else 'caption': ?caption?.trim(),
        },
      ),
    );
  }

  @override
  Future<void> delete(String evidenceId) async {
    await _call<dynamic>(() => _dio.delete<dynamic>('/evidence/$evidenceId'));
  }

  @override
  Future<int> bulkVisibility(
    String orderId,
    List<String> ids,
    EvidenceVisibility visibility,
  ) async {
    final json = await _call<Map<String, dynamic>>(
      () => _dio.post<Map<String, dynamic>>(
        '/work-orders/$orderId/evidence/bulk-visibility',
        data: {'ids': ids, 'visibility': visibility.wire},
      ),
    );
    return json['updated'] as int;
  }

  Future<T> _call<T>(Future<Response<T>> Function() request) async {
    try {
      final res = await request();
      return res.data as T;
    } catch (e) {
      throw mapDioError(e);
    }
  }
}
