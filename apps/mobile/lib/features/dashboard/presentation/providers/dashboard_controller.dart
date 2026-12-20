import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../auth/domain/entities/auth_entities.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../../domain/work_order_status.dart';
import '../../../orders/domain/entities/order_entities.dart';
import '../../../../domain/cursor_page.dart';
import '../../domain/entities/dashboard_data.dart';

/// Estados abiertos que se cuentan en el resumen (en el orden del flujo de trabajo).
const openStatuses = [
  WorkOrderStatus.received,
  WorkOrderStatus.diagnosing,
  WorkOrderStatus.awaitingApproval,
  WorkOrderStatus.inRepair,
  WorkOrderStatus.waitingParts,
  WorkOrderStatus.readyForPickup,
];

const dashboardPageSize = 100;
const dashboardListSize = 5;

/// Arma el resumen a partir de las órdenes abiertas de cada estado. Pura: testeable.
DashboardData buildDashboard(
  Map<WorkOrderStatus, CursorPage<OrderSummary>> byStatus,
  DateTime nowUtc,
) {
  final counts = {
    for (final s in openStatuses)
      s: StatusCount(
        count: byStatus[s]?.items.length ?? 0,
        hasMore: byStatus[s]?.nextCursor != null,
      ),
  };
  final all = [for (final s in openStatuses) ...?byStatus[s]?.items];
  final withDate = all.where((o) => o.promisedAt != null).toList();
  final today = toWorkshopTime(nowUtc);
  bool isToday(DateTime d) {
    final w = toWorkshopTime(d);
    return w.year == today.year && w.month == today.month && w.day == today.day;
  }

  final overdue =
      withDate
          .where(
            (o) =>
                DateTime.parse(o.promisedAt!).isBefore(nowUtc) &&
                !isToday(DateTime.parse(o.promisedAt!)),
          )
          .toList()
        ..sort((a, b) => a.promisedAt!.compareTo(b.promisedAt!));
  final dueToday =
      withDate.where((o) => isToday(DateTime.parse(o.promisedAt!))).toList()
        ..sort((a, b) => a.promisedAt!.compareTo(b.promisedAt!));
  return DashboardData(
    counts: counts,
    overdue: overdue.take(dashboardListSize).toList(),
    dueToday: dueToday.take(dashboardListSize).toList(),
  );
}

/// Resumen del taller/mecánico. El técnico ve solo lo suyo (la API además lo impone).
class DashboardNotifier extends AsyncNotifier<DashboardData> {
  @override
  Future<DashboardData> build() async {
    final me = ref.watch(meProvider);
    final repo = ref.watch(ordersRepositoryProvider);
    final assigned = me?.role == MembershipRole.technician ? 'me' : null;
    final pages = await Future.wait([
      for (final s in openStatuses)
        repo.list(status: s, assigned: assigned, limit: dashboardPageSize),
    ]);
    return buildDashboard({
      for (var i = 0; i < openStatuses.length; i++) openStatuses[i]: pages[i],
    }, DateTime.now().toUtc());
  }

  Future<void> reload() async {
    ref.invalidateSelf(asReload: true);
    try {
      await future;
    } catch (_) {
      // El error queda en el estado del provider.
    }
  }
}

final dashboardProvider =
    AsyncNotifierProvider.autoDispose<DashboardNotifier, DashboardData>(
      DashboardNotifier.new,
    );
