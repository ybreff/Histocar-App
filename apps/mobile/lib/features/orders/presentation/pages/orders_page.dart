import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../auth/domain/entities/auth_entities.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/ui/state_views.dart';
import '../../../../core/ui/theme.dart';
import '../../../../domain/work_order_status.dart';
import '../../../auth/presentation/widgets/account_menu.dart';
import '../providers/orders_list_controller.dart';
import '../../../evidence/presentation/widgets/upload_status_bar.dart';
import '../widgets/order_card.dart';

class OrdersPage extends ConsumerStatefulWidget {
  const OrdersPage({super.key});

  @override
  ConsumerState<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends ConsumerState<OrdersPage> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) {
        ref.read(ordersListControllerProvider.notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      ref.read(ordersListControllerProvider.notifier).setQuery(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ordersListControllerProvider);
    final controller = ref.read(ordersListControllerProvider.notifier);
    final isTechnician =
        ref.watch(meProvider)?.role == MembershipRole.technician;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Órdenes'),
        actions: const [AccountMenu()],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(kPageGutter, 4, kPageGutter, 8),
            child: TextField(
              controller: _search,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              maxLength: 100,
              decoration: InputDecoration(
                hintText: 'Número (OT-000123) o patente',
                prefixIcon: const Icon(Icons.search),
                counterText: '',
                isDense: true,
                suffixIcon: state.query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Borrar búsqueda',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          controller.setQuery('');
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: kPageGutter),
              children: [
                if (!isTechnician)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: const Text('Solo mías'),
                      selected: state.mineOnly,
                      onSelected: controller.setMineOnly,
                    ),
                  ),
                for (final status in WorkOrderStatus.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(status.label),
                      selected: state.statuses.contains(status),
                      onSelected: (_) => controller.toggleStatus(status),
                    ),
                  ),
              ],
            ),
          ),
          const UploadStatusBar(),
          Expanded(child: _body(state, controller, isTechnician)),
        ],
      ),
    );
  }

  Widget _body(
    OrdersListState state,
    OrdersListController controller,
    bool isTechnician,
  ) {
    if (state.isLoading && state.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.items.isEmpty) {
      return ErrorView(
        title: 'No pudimos cargar las órdenes',
        message: apiErrorMessage(state.error!),
        onRetry: controller.refresh,
      );
    }
    if (state.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: controller.refresh,
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: c.maxHeight,
              child: state.hasFilters
                  ? EmptyView(
                      title: 'No hay órdenes con esos filtros',
                      description:
                          'Probá con otro estado o una búsqueda distinta.',
                      action: OutlinedButton(
                        onPressed: () {
                          _search.clear();
                          controller.clearFilters();
                        },
                        child: const Text('Limpiar filtros'),
                      ),
                    )
                  : EmptyView(
                      title: (isTechnician || state.mineOnly)
                          ? 'No tenés órdenes asignadas'
                          : 'Todavía no hay órdenes',
                      description: (isTechnician || state.mineOnly)
                          ? 'Cuando te asignen una orden la vas a ver acá.'
                          : 'Cuando recibas un vehículo, creá la orden de trabajo y la vas a ver acá.',
                    ),
            ),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 32),
        itemCount:
            state.items.length +
            (state.hasMore || state.loadMoreError != null ? 1 : 0),
        itemBuilder: (context, i) {
          if (i < state.items.length) {
            final order = state.items[i];
            return OrderCard(
              order: order,
              onTap: () => context.push('/orders/${order.id}'),
            );
          }
          if (state.loadMoreError != null) {
            return Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(
                    apiErrorMessage(state.loadMoreError!),
                    textAlign: TextAlign.center,
                  ),
                  TextButton(
                    onPressed: controller.loadMore,
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            );
          }
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        },
      ),
    );
  }
}
