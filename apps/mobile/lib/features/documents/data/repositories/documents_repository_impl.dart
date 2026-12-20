import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../domain/entities/order_document.dart';
import '../../domain/repositories/documents_repository.dart';

class DioDocumentsRepository implements DocumentsRepository {
  DioDocumentsRepository(this._dio);

  final Dio _dio;

  @override
  Future<Uint8List> estimatePdf(String estimateId) =>
      _bytes('/estimates/$estimateId/pdf');

  @override
  Future<Uint8List> orderPdf(String orderId, OrderDocument type) =>
      _bytes('/work-orders/$orderId/pdf', {'type': type.wire});

  Future<Uint8List> _bytes(String path, [Map<String, dynamic>? query]) async {
    try {
      final res = await _dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'Accept': 'application/pdf'},
        ),
      );
      return Uint8List.fromList(res.data ?? const []);
    } catch (e) {
      throw mapDioError(e);
    }
  }
}
