import '../../domain/entities/portal_link_entities.dart';

PortalLinkStatus portalLinkStatusFromJson(Map<String, dynamic> j) =>
    PortalLinkStatus(
      active: j['active'] as bool? ?? false,
      expiresAt: j['expiresAt'] as String?,
      lastAccessAt: j['lastAccessAt'] as String?,
      accessCount: j['accessCount'] as int? ?? 0,
    );

PortalLinkCreated portalLinkCreatedFromJson(Map<String, dynamic> j) =>
    PortalLinkCreated(
      url: j['url'] as String,
      expiresAt: j['expiresAt'] as String,
      whatsappText: j['whatsappText'] as String? ?? '',
      whatsappUrl: j['whatsappUrl'] as String? ?? '',
    );
