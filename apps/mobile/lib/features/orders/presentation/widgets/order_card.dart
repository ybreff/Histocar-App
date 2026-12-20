import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/formatters.dart';
import '../../../../core/ui/app_widgets.dart';
import '../../../../core/ui/status_badge.dart';
import '../../../../core/ui/theme.dart';
import '../../domain/entities/order_entities.dart';

class OrderCard extends StatelessWidget {
  const OrderCard({required this.order, required this.onTap, super.key});

  final OrderSummary order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overdue = order.isOverdue(DateTime.now());
    final vehicle = order.vehicle.description;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: kPageGutter, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    formatWorkOrderNumber(order.number),
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.accentDark,
                    ),
                  ),
                  const Spacer(),
                  StatusBadge(order.status),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const IconCircle(icon: Icons.directions_car),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          vehicle.isEmpty
                              ? order.vehicle.plate
                              : '${order.vehicle.plate} · $vehicle',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          order.customer.fullName,
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 16,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.assignee?.fullName ?? 'Sin asignar',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const Icon(
                    Icons.event_outlined,
                    size: 16,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    order.promisedAt == null
                        ? 'Sin fecha'
                        : 'Entrega ${formatDateTime(order.promisedAt!)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: overdue ? theme.colorScheme.error : null,
                      fontWeight: overdue ? FontWeight.w700 : null,
                    ),
                  ),
                ],
              ),
              if (overdue)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Vencida',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
