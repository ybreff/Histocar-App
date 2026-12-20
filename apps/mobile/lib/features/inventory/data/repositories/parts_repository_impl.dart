import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../domain/entities/part.dart';
import '../../domain/repositories/parts_repository.dart';
import '../mappers/part_mappers.dart';

class DioPartsRepository implements PartsRepository {
  DioPartsRepository(this._dio);

  final Dio _dio;

  @override
  Future<List<Part>> search(String q, {int limit = 8}) async {
    try {
      final text = q.trim();
      final res = await _dio.get<Map<String, dynamic>>(
        '/inventory/parts',
        queryParameters: {
          'limit': limit,
          'active': 'true',
          if (text.isNotEmpty) 'q': text,
        },
      );
      return [
        for (final p in res.data!['items'] as List)
          partFromJson(p as Map<String, dynamic>),
      ];
    } catch (e) {
      throw mapDioError(e);
    }
  }

  @override
  Future<Part?> get(String id) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/inventory/parts/$id');
      return partFromJson(res.data!);
    } catch (e) {
      final error = mapDioError(e);
      if (error.status == 404) return null;
      throw error;
    }
  }
}
