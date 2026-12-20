import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../domain/entities/search_entities.dart';
import '../mappers/search_mappers.dart';
import '../../domain/repositories/search_repository.dart';

class DioSearchRepository implements SearchRepository {
  DioSearchRepository(this._dio);

  final Dio _dio;

  @override
  Future<SearchResults> search(String q) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/search',
        queryParameters: {'q': q.trim()},
      );
      return searchResultsFromJson(res.data!);
    } catch (e) {
      throw mapDioError(e);
    }
  }
}
