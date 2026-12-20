/// Estado del enlace de seguimiento de una orden. Nunca incluye el enlace en sí: el servidor solo
/// guarda su huella, por eso se muestra una única vez al crearlo.
class PortalLinkStatus {
  const PortalLinkStatus({
    required this.active,
    required this.expiresAt,
    required this.lastAccessAt,
    required this.accessCount,
  });

  final bool active;
  final String? expiresAt;
  final String? lastAccessAt;
  final int accessCount;

  /// La API no distingue vencido de revocado: se infiere por la fecha.
  bool isExpired(DateTime now) =>
      !active && expiresAt != null && DateTime.parse(expiresAt!).isBefore(now);
}

/// Enlace recién creado. [url] se muestra UNA vez.
class PortalLinkCreated {
  const PortalLinkCreated({
    required this.url,
    required this.expiresAt,
    required this.whatsappText,
    required this.whatsappUrl,
  });

  final String url;
  final String expiresAt;
  final String whatsappText;

  /// `wa.me` con el teléfono del cliente si lo hay; si no, genérico.
  final String whatsappUrl;
}
