import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../../core/ui/app_widgets.dart';
import '../../../../core/ui/state_views.dart';
import '../../../../core/ui/status_badge.dart';
import '../../../../core/ui/theme.dart';
import '../../../../domain/work_order_status.dart';
import '../../../auth/presentation/widgets/account_menu.dart';
import '../../../orders/presentation/providers/orders_list_controller.dart';
import '../../../orders/domain/entities/order_entities.dart';
import '../providers/dashboard_controller.dart';
import '../../domain/entities/dashboard_data.dart';

/// Resumen: cuántas órdenes hay en cada estado y cuáles vencen hoy o ya vencieron.
class SummaryPage extends ConsumerWidget {
  const SummaryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dashboardProvider);
    final me = ref.watch(meProvider);
    final name = (me?.user.fullName ?? '').split(' ').first;
    return Scaffold(
      body: SafeArea(
        child: data.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(
            title: 'No pudimos cargar el resumen',
            message: apiErrorMessage(e),
            onRetry: () => ref.invalidate(dashboardProvider),
          ),
          data: (d) => RefreshIndicator(
            onRefresh: () => ref.read(dashboardProvider.notifier).reload(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                kPageGutter,
                8,
                kPageGutter,
                32,
              ),
              children: [
                _Welcome(name: name, workshop: me?.workshop?.name ?? ''),
                const SizedBox(height: 20),
                _Hero(data: d),
                const SizedBox(height: 24),
                const SectionTitle('Órdenes abiertas'),
                const SizedBox(height: 8),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 2.1,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  children: [
                    for (final s in openStatuses)
                      StatTile(
                        icon: statusIcon(s),
                        iconColor: statusColors(s).foreground,
                        value: d.counts[s]!.label,
                        label: s.label,
                        onTap: () {
                          ref
                              .read(ordersListControllerProvider.notifier)
                              .showOnly(s);
                          context.go('/orders');
                        },
                      ),
                  ],
                ),
                _Block(
                  title: 'Vencidas',
                  empty: 'No hay entregas vencidas.',
                  orders: d.overdue,
                ),
                _Block(
                  title: 'Se entregan hoy',
                  empty: 'No hay entregas para hoy.',
                  orders: d.dueToday,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.name, required this.workshop});

  final String name;
  final String workshop;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                workshop.isEmpty ? 'Bienvenido' : 'Bienvenido a $workshop',
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              Text(
                name,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        const AccountMenu(),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final total = data.totalOpen;
    final ready = data.counts[WorkOrderStatus.readyForPickup]?.count ?? 0;
    final overdue = data.overdue.length;
    return HeroCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  total == 0
                      ? 'No hay órdenes abiertas'
                      : overdue > 0
                      ? '$total abiertas, $overdue vencidas'
                      : '$total abiertas, ninguna vencida',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primary,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () => context.go('/orders'),
                  child: const Text('Ver órdenes'),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ProgressRing(
                value: total == 0 ? 0 : ready / total,
                label: '$ready/$total',
              ),
              const SizedBox(height: 6),
              const Text(
                'Listas para retirar',
                style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({
    required this.title,
    required this.empty,
    required this.orders,
  });

  final String title;
  final String empty;
  final List<OrderSummary> orders;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        SectionTitle(title),
        const SizedBox(height: 8),
        if (orders.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.tile,
              borderRadius: BorderRadius.circular(kCardRadius),
            ),
            child: Text(empty, style: const TextStyle(color: AppColors.muted)),
          )
        else
          for (final o in orders)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  title: Text(
                    '${formatWorkOrderNumber(o.number)} · ${o.vehicle.plate}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${o.customer.fullName}\nEntrega ${formatDateTime(o.promisedAt!)}',
                  ),
                  isThreeLine: true,
                  trailing: StatusBadge(o.status),
                  onTap: () => context.push('/orders/${o.id}'),
                ),
              ),
            ),
      ],
    );
  }
}
