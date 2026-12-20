import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../domain/entities/portal_link_entities.dart';
import '../mappers/portal_link_mappers.dart';
import '../../domain/repositories/portal_link_repository.dart';

class DioPortalLinkRepository implements PortalLinkRepository {
  DioPortalLinkRepository(this._dio);

  final Dio _dio;

  @override
  Future<PortalLinkStatus> status(String orderId) async =>
      portalLinkStatusFromJson(
        await _call(
          () => _dio.get<Map<String, dynamic>>(
            '/work-orders/$orderId/portal-link',
          ),
        ),
      );

  @override
  Future<PortalLinkCreated> create(
    String orderId, {
    required String idempotencyKey,
  }) async => portalLinkCreatedFromJson(
    await _call(
      () => _dio.post<Map<String, dynamic>>(
        '/work-orders/$orderId/portal-link',
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      ),
    ),
  );

  @override
  Future<void> revoke(String orderId) async {
    await _call(
      () => _dio.delete<Map<String, dynamic>>(
        '/work-orders/$orderId/portal-link',
      ),
    );
  }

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
