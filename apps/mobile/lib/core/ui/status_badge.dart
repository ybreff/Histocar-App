import 'package:material_ui/material_ui.dart';

import '../../domain/work_order_status.dart';
import 'theme.dart';

/// Etiqueta de estado de la orden con los colores del panel web.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});

  final WorkOrderStatus status;

  @override
  Widget build(BuildContext context) {
    final c = statusColors(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: c.foreground,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}
