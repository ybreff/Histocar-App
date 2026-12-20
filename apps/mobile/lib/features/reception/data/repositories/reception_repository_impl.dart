import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../domain/entities/reception_draft.dart';
import '../../domain/entities/reception_model.dart';
import '../../domain/entities/reception_results.dart';
import '../mappers/reception_mappers.dart';
import '../../domain/repositories/reception_repository.dart';

class DioReceptionRepository implements ReceptionRepository {
  DioReceptionRepository(this._dio);

  final Dio _dio;

  @override
  Future<Reception> get(String orderId) async => receptionFromJson(
    await _call(
      () => _dio.get<Map<String, dynamic>>('/work-orders/$orderId/reception'),
    ),
  );

  @override
  Future<SaveResult> save(
    String orderId, {
    required int version,
    required ReceptionDraft draft,
  }) async {
    final json = await _call(
      () => _dio.put<Map<String, dynamic>>(
        '/work-orders/$orderId/reception',
        data: draft.toRequest(),
        options: Options(headers: {'If-Match': '$version'}),
      ),
    );
    return SaveResult(
      reception: receptionFromJson(json),
      warnings: [for (final w in (json['warnings'] as List? ?? const [])) '$w'],
    );
  }

  @override
  Future<SignatureUploadTicket> signatureUploadUrl(
    String orderId, {
    required int sizeBytes,
    required String idempotencyKey,
  }) async {
    final json = await _call(
      () => _dio.post<Map<String, dynamic>>(
        '/work-orders/$orderId/reception/signature-upload-url',
        data: {'mimeType': 'image/png', 'sizeBytes': sizeBytes},
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      ),
    );
    return SignatureUploadTicket(
      uploadUrl: json['uploadUrl'] as String,
      headers: {
        for (final e in (json['headers'] as Map).entries)
          e.key as String: '${e.value}',
      },
      expiresAt: DateTime.parse(json['expiresAt'] as String),
    );
  }

  @override
  Future<Reception> sign(
    String orderId, {
    required int version,
    required String signedByName,
  }) async => receptionFromJson(
    await _call(
      () => _dio.post<Map<String, dynamic>>(
        '/work-orders/$orderId/reception/sign',
        data: {'signedByName': signedByName.trim(), 'signatureConfirmed': true},
        options: Options(headers: {'If-Match': '$version'}),
      ),
    ),
  );

  Future<Map<String, dynamic>> _call(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) async {
    try {
      return (await request()).data!;
    } catch (e) {
      throw mapDioError(e);
    }
  }
}
