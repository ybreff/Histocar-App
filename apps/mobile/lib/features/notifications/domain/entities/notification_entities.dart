class AppNotification {
  const AppNotification({
    required this.id,
    required this.template,
    required this.payload,
    required this.createdAt,
    required this.readAt,
  });

  final String id;

  /// Cómo mostrarla (`work-order-assigned`, `estimate-approved`…).
  final String template;

  /// Ids y lo mínimo para mostrarla; nunca importes.
  final Map<String, Object?> payload;
  final String createdAt;
  final String? readAt;

  bool get isUnread => readAt == null;

  AppNotification asRead(String at) => AppNotification(
    id: id,
    template: template,
    payload: payload,
    createdAt: createdAt,
    readAt: readAt ?? at,
  );
}

class NotificationsResult {
  const NotificationsResult({
    required this.items,
    required this.nextCursor,
    required this.unreadCount,
  });

  final List<AppNotification> items;
  final String? nextCursor;

  /// No leídas del usuario (para la insignia): independiente de la página.
  final int unreadCount;
}
