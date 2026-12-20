import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/features/notifications/data/mappers/notification_mappers.dart';
import 'package:gestiontm_mobile/features/search/domain/entities/search_entities.dart';
import 'package:gestiontm_mobile/features/notifications/domain/entities/notification_entities.dart';
import 'package:gestiontm_mobile/features/notifications/domain/repositories/notifications_repository.dart';
import 'package:gestiontm_mobile/features/search/domain/repositories/search_repository.dart';

class FakeSearchRepository implements SearchRepository {
  FakeSearchRepository([this.results = const SearchResults()]);

  SearchResults results;
  final List<String> queries = [];
  Object? error;

  @override
  Future<SearchResults> search(String q) async {
    queries.add(q);
    if (error != null) throw error!;
    return results;
  }
}

Map<String, dynamic> notificationJson(
  String id,
  String template, {
  Map<String, Object?> payload = const {},
  bool read = false,
  String? at,
}) => {
  'id': id,
  'template': template,
  'payload': payload,
  'createdAt': at ?? '2026-12-05T15:00:00.000Z',
  'readAt': read ? '2026-12-05T16:00:00.000Z' : null,
};

/// Bandeja en memoria con cursor por índice y contador de no leídas.
class FakeNotificationsRepository implements NotificationsRepository {
  FakeNotificationsRepository([List<Map<String, dynamic>>? items])
    : items = items ?? [];

  final List<Map<String, dynamic>> items;
  final List<String> calls = [];
  Object? error;
  Object? markError;
  int pageSize = 25;

  int get unread => items.where((j) => j['readAt'] == null).length;

  @override
  Future<NotificationsResult> list({
    bool unreadOnly = false,
    String? cursor,
    int limit = 25,
  }) async {
    calls.add('list:${unreadOnly ? 'unread' : 'all'}:${cursor ?? '-'}:$limit');
    if (error != null) throw error!;
    final rows = items
        .where((j) => !unreadOnly || j['readAt'] == null)
        .toList();
    final start = cursor == null ? 0 : int.parse(cursor);
    final size = limit < pageSize ? limit : pageSize;
    final end = (start + size).clamp(0, rows.length);
    return NotificationsResult(
      items: [
        for (final j in rows.sublist(start, end)) appNotificationFromJson(j),
      ],
      nextCursor: end < rows.length ? '$end' : null,
      unreadCount: unread,
    );
  }

  @override
  Future<void> markRead(String id) async {
    calls.add('read:$id');
    if (markError != null) throw markError!;
    final j = items.firstWhere((x) => x['id'] == id);
    j['readAt'] ??= '2026-12-05T17:00:00.000Z';
  }

  @override
  Future<int> markAllRead() async {
    calls.add('readAll');
    if (markError != null) throw markError!;
    var n = 0;
    for (final j in items) {
      if (j['readAt'] == null) {
        j['readAt'] = '2026-12-05T17:00:00.000Z';
        n++;
      }
    }
    return n;
  }
}

ApiException searchError() => const ApiException.network();
