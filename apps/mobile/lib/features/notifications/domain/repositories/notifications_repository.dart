import '../entities/notification_entities.dart';

abstract interface class NotificationsRepository {
  Future<NotificationsResult> list({
    bool unreadOnly = false,
    String? cursor,
    int limit = 25,
  });
  Future<void> markRead(String id);
  Future<int> markAllRead();
}
