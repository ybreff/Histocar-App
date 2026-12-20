import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../domain/entities/customer_entities.dart';
import '../../../../domain/cursor_page.dart';
import '../mappers/customer_mappers.dart';
import '../../domain/repositories/customers_repository.dart';

class DioCustomersRepository implements CustomersRepository {
  DioCustomersRepository(this._dio);

  final Dio _dio;

  @override
  Future<CursorPage<Customer>> list({
    String? q,
    String? cursor,
    int limit = 8,
  }) async {
    final json = await _call(
      () => _dio.get<Map<String, dynamic>>(
        '/customers',
        queryParameters: {
          'limit': limit,
          if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
          'cursor': ?cursor,
        },
      ),
    );
    return CursorPage(
      items: [
        for (final i in json['items'] as List)
          customerFromJson(i as Map<String, dynamic>),
      ],
      nextCursor: json['nextCursor'] as String?,
    );
  }

  @override
  Future<Customer> get(String id) async => customerFromJson(
    await _call(() => _dio.get<Map<String, dynamic>>('/customers/$id')),
  );

  @override
  Future<Customer> create({
    required String fullName,
    required String? phone,
  }) async => customerFromJson(
    await _call(
      () => _dio.post<Map<String, dynamic>>(
        '/customers',
        data: {'kind': 'PERSON', 'fullName': fullName.trim(), 'phone': phone},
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
