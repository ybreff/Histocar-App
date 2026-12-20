import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../../../domain/work_order_status.dart';
import '../../domain/entities/order_entities.dart';
import '../../../../domain/cursor_page.dart';
import '../../domain/entities/order_requests.dart';
import '../mappers/order_mappers.dart';
import '../../domain/repositories/orders_repository.dart';

class DioOrdersRepository implements OrdersRepository {
  DioOrdersRepository(this._dio);

  final Dio _dio;

  @override
  Future<CursorPage<OrderSummary>> list({
    WorkOrderStatus? status,
    String? assigned,
    String? q,
    String? cursor,
    String? vehicleId,
    int limit = 25,
  }) async {
    final json = await _get('/work-orders', {
      'limit': limit,
      'status': ?status?.wire,
      'assigned': ?assigned,
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      'cursor': ?cursor,
      'vehicleId': ?vehicleId,
    });
    return CursorPage(
      items: [
        for (final i in json['items'] as List)
          orderSummaryFromJson(i as Map<String, dynamic>),
      ],
      nextCursor: json['nextCursor'] as String?,
    );
  }

  @override
  Future<WorkOrderDetail> get(String id) async =>
      workOrderDetailFromJson(await _get('/work-orders/$id'));

  @override
  Future<List<StatusHistoryEntry>> history(String id) async {
    final json = await _get('/work-orders/$id/history');
    return [
      for (final i in json['items'] as List)
        statusHistoryEntryFromJson(i as Map<String, dynamic>),
    ];
  }

  @override
  Future<WorkOrderDetail> changeStatus(
    String id, {
    required WorkOrderStatus to,
    required int version,
    String? note,
    String? publicNote,
    bool approvalOverride = false,
  }) async {
    final json = await _send(
      'POST',
      '/work-orders/$id/status',
      version: version,
      body: {
        'toStatus': to.wire,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        if (publicNote != null && publicNote.trim().isNotEmpty)
          'publicNote': publicNote.trim(),
        if (approvalOverride) 'approvalOverride': true,
      },
    );
    return workOrderDetailFromJson(json);
  }

  @override
  Future<WorkOrderDetail> update(
    String id, {
    required int version,
    required OrderPatch patch,
  }) async {
    final json = await _send(
      'PATCH',
      '/work-orders/$id',
      version: version,
      body: patch.fields,
    );
    return workOrderDetailFromJson(json);
  }

  @override
  Future<ItemsResult> setItems(
    String id, {
    required int version,
    required List<Map<String, Object?>> items,
    String? currency,
  }) async {
    final json = await _send(
      'PUT',
      '/work-orders/$id/items',
      version: version,
      body: {'items': items, 'currency': ?currency},
    );
    return itemsResultFromJson(json);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    required int version,
    required Object body,
  }) async {
    try {
      final res = await _dio.request<Map<String, dynamic>>(
        path,
        data: body,
        options: Options(method: method, headers: {'If-Match': '$version'}),
      );
      return res.data!;
    } catch (e) {
      throw mapDioError(e);
    }
  }

  @override
  Future<CreatedOrder> create({
    required String vehicleId,
    required String customerId,
    required String idempotencyKey,
    String? complaint,
    int? mileage,
    String? promisedAt,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/work-orders',
        data: {
          'vehicleId': vehicleId,
          'customerId': customerId,
          if (complaint != null && complaint.trim().isNotEmpty)
            'customerComplaint': complaint.trim(),
          'mileage': ?mileage,
          'promisedAt': ?promisedAt,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      final json = res.data!;
      return CreatedOrder(
        order: workOrderDetailFromJson(json),
        warnings: [
          for (final w in (json['warnings'] as List? ?? const [])) '$w',
        ],
      );
    } catch (e) {
      throw mapDioError(e);
    }
  }

  @override
  Future<void> assign(String id, String? membershipId) async {
    try {
      await _dio.put<dynamic>(
        '/work-orders/$id/assignee',
        data: {'membershipId': membershipId},
      );
    } catch (e) {
      throw mapDioError(e);
    }
  }

  Future<Map<String, dynamic>> _get(
    String path, [
    Map<String, dynamic>? query,
  ]) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        path,
        queryParameters: query,
      );
      return res.data!;
    } catch (e) {
      throw mapDioError(e);
    }
  }
}
