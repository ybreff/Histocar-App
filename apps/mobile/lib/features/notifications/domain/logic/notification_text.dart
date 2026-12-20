import '../../../../domain/work_order_status.dart';
import '../entities/notification_entities.dart';

/// Cómo se muestra una notificación y a dónde lleva. Textos del panel web (`es.notifications.ts`).
class NotificationView {
  const NotificationView({
    required this.title,
    required this.description,
    this.orderId,
  });

  final String title;
  final String description;

  /// Si lleva a una orden, su id (para abrirla al tocar).
  final String? orderId;
}

String? _s(Map<String, Object?> p, String k) {
  final v = p[k];
  return v is String && v.isNotEmpty ? v : null;
}

String _statusLabel(String? wire) =>
    WorkOrderStatus.tryParse(wire)?.label ?? (wire ?? '—');

NotificationView describeNotification(AppNotification n) {
  final p = n.payload;
  final order = _s(p, 'workOrderNumber') ?? 'la orden';
  final plate = _s(p, 'plate') ?? '';
  final orderId = _s(p, 'workOrderId');
  final orderPlate = plate.isEmpty ? order : '$order · $plate';

  String withBy(String? by, String Function(String) with_, String without) =>
      by == null ? without : with_(by);

  switch (n.template) {
    case 'estimate-approved' || 'estimate-rejected':
      final approved = n.template == 'estimate-approved';
      final channel = switch (_s(p, 'channel')) {
        'OWNER_PORTAL' => 'desde el portal',
        'IN_PERSON' => 'en persona',
        'PHONE' => 'por teléfono',
        _ => 'por otro medio',
      };
      return NotificationView(
        title: approved ? 'Presupuesto aprobado' : 'Presupuesto rechazado',
        description:
            '${_s(p, 'estimateNumber') ?? 'El presupuesto'} (versión ${p['estimateVersion'] ?? '?'}) '
            'de la orden $order: ${approved ? 'aprobado' : 'rechazado'} por ${_s(p, 'decidedByName') ?? 'el cliente'}, $channel.',
        orderId: orderId,
      );
    case 'work-order-created':
      return NotificationView(
        title: 'Nueva orden de trabajo',
        description: withBy(
          _s(p, 'createdByName'),
          (by) => '$orderPlate, creada por $by.',
          '$orderPlate.',
        ),
        orderId: orderId,
      );
    case 'work-order-assigned':
      return NotificationView(
        title: 'Te asignaron una orden',
        description: withBy(
          _s(p, 'assignedByName'),
          (by) => '$orderPlate, asignada por $by.',
          '$orderPlate.',
        ),
        orderId: orderId,
      );
    case 'work-order-unassigned':
      return NotificationView(
        title: 'Ya no tenés asignada una orden',
        description: withBy(
          _s(p, 'assignedByName'),
          (by) => '$orderPlate: la reasignó $by.',
          '$orderPlate.',
        ),
        orderId: orderId,
      );
    case 'work-order-status-changed':
      final change =
          'de ${_statusLabel(_s(p, 'from'))} a ${_statusLabel(_s(p, 'to'))}';
      return NotificationView(
        title: 'Cambió el estado de una orden',
        description: withBy(
          _s(p, 'changedByName'),
          (by) => '$orderPlate: $change, por $by.',
          '$orderPlate: $change.',
        ),
        orderId: orderId,
      );
    case 'maintenance-due':
      return NotificationView(
        title: p['reminder'] == true
            ? 'Recordatorio de mantenimiento'
            : 'Mantenimiento por vencer',
        description:
            '${_s(p, 'kind') ?? 'Mantenimiento'} · ${plate.isEmpty ? '—' : plate}',
      );
    default:
      return NotificationView(
        title: 'Tenés una notificación nueva',
        description: 'Abrí la sección correspondiente para ver los detalles.',
        orderId: orderId,
      );
  }
}
