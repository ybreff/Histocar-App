import '../../domain/entities/notification_entities.dart';

AppNotification appNotificationFromJson(Map<String, dynamic> j) =>
    AppNotification(
      id: j['id'] as String,
      template: j['template'] as String,
      payload: Map<String, Object?>.from(j['payload'] as Map? ?? const {}),
      createdAt: j['createdAt'] as String,
      readAt: j['readAt'] as String?,
    );
