import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../mappers/notification_mappers.dart';
import '../../domain/entities/notification_entities.dart';
import '../../domain/repositories/notifications_repository.dart';

class DioNotificationsRepository implements NotificationsRepository {
  DioNotificationsRepository(this._dio);

  final Dio _dio;

  @override
  Future<NotificationsResult> list({
    bool unreadOnly = false,
    String? cursor,
    int limit = 25,
  }) async {
    final json = await _call(
      () => _dio.get<Map<String, dynamic>>(
        '/notifications',
        queryParameters: {
          'limit': limit,
          if (unreadOnly) 'unread': 'true',
          'cursor': ?cursor,
        },
      ),
    );
    return NotificationsResult(
      items: [
        for (final i in json['items'] as List)
          appNotificationFromJson(i as Map<String, dynamic>),
      ],
      nextCursor: json['nextCursor'] as String?,
      unreadCount: json['unreadCount'] as int? ?? 0,
    );
  }

  @override
  Future<void> markRead(String id) async {
    await _call(
      () => _dio.post<Map<String, dynamic>>('/notifications/$id/read'),
    );
  }

  @override
  Future<int> markAllRead() async {
    final json = await _call(
      () => _dio.post<Map<String, dynamic>>('/notifications/read-all'),
    );
    return json['updated'] as int? ?? 0;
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
