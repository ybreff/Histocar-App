import '../../../../domain/work_order_status.dart';
import '../../../orders/domain/entities/order_entities.dart';

class StatusCount {
  const StatusCount({required this.count, required this.hasMore});

  final int count;

  /// Hay más de [dashboardPageSize]: se muestra "100+".
  final bool hasMore;

  String get label => hasMore ? '$count+' : '$count';
}

class DashboardData {
  const DashboardData({
    required this.counts,
    required this.overdue,
    required this.dueToday,
  });

  final Map<WorkOrderStatus, StatusCount> counts;

  /// Abiertas con entrega prometida vencida (la más atrasada primero), hasta 5.
  final List<OrderSummary> overdue;

  /// Abiertas que se prometieron para hoy (hora de Montevideo), hasta 5.
  final List<OrderSummary> dueToday;

  int get totalOpen => counts.values.fold(0, (n, c) => n + c.count);
}
