import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../auth/domain/entities/auth_entities.dart';
import '../../../../core/error/api_exception.dart';
import '../../../../domain/work_order_status.dart';
import '../../domain/entities/order_entities.dart';
import '../../domain/usecases/order_list_loader.dart';

class OrdersListState {
  const OrdersListState({
    this.statuses = const {},
    this.mineOnly = true,
    this.query = '',
    this.items = const [],
    this.hasMore = false,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.error,
    this.loadMoreError,
  });

  final Set<WorkOrderStatus> statuses;
  final bool mineOnly;
  final String query;
  final List<OrderSummary> items;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final ApiException? error;
  final ApiException? loadMoreError;

  bool get hasFilters => statuses.isNotEmpty || query.isNotEmpty;

  OrdersListState copyWith({
    Set<WorkOrderStatus>? statuses,
    bool? mineOnly,
    String? query,
    List<OrderSummary>? items,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    ApiException? Function()? error,
    ApiException? Function()? loadMoreError,
  }) => OrdersListState(
    statuses: statuses ?? this.statuses,
    mineOnly: mineOnly ?? this.mineOnly,
    query: query ?? this.query,
    items: items ?? this.items,
    hasMore: hasMore ?? this.hasMore,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    error: error != null ? error() : this.error,
    loadMoreError: loadMoreError != null ? loadMoreError() : this.loadMoreError,
  );
}

/// Lista de órdenes del mecánico. El técnico siempre ve solo las suyas (la API lo impone; acá
/// además se envía `assigned=me`). El resto de los roles puede alternar "Solo mías".
class OrdersListController extends Notifier<OrdersListState> {
  OrderListLoader? _loader;
  int _generation = 0;

  bool get _isTechnician =>
      ref.read(meProvider)?.role == MembershipRole.technician;

  @override
  OrdersListState build() {
    // Se reinicia al cambiar de usuario o de taller.
    ref.watch(sessionIdentityProvider);
    _loader = null;
    Future.microtask(refresh);
    return const OrdersListState();
  }

  String? get _assigned => (_isTechnician || state.mineOnly) ? 'me' : null;

  /// Primera carga con los filtros actuales (y pull-to-refresh).
  Future<void> refresh() async {
    final generation = ++_generation;
    state = state.copyWith(
      isLoading: true,
      error: () => null,
      loadMoreError: () => null,
    );
    final loader = OrderListLoader(
      repository: ref.read(ordersRepositoryProvider),
      statuses: state.statuses.toList()
        ..sort((a, b) => a.index.compareTo(b.index)),
      assigned: _assigned,
      query: state.query.isEmpty ? null : state.query,
    );
    try {
      await loader.loadFirst();
      if (generation != _generation) return;
      _loader = loader;
      final merged = loader.merged;
      state = state.copyWith(
        items: merged.items,
        hasMore: merged.hasMore,
        isLoading: false,
      );
    } catch (e) {
      if (generation != _generation) return;
      state = state.copyWith(isLoading: false, error: () => asApiException(e));
    }
  }

  Future<void> loadMore() async {
    final loader = _loader;
    if (loader == null ||
        state.isLoading ||
        state.isLoadingMore ||
        !loader.hasMore) {
      return;
    }
    final generation = _generation;
    state = state.copyWith(isLoadingMore: true, loadMoreError: () => null);
    try {
      await loader.loadMore();
      if (generation != _generation) return;
      final merged = loader.merged;
      state = state.copyWith(
        items: merged.items,
        hasMore: merged.hasMore,
        isLoadingMore: false,
      );
    } catch (e) {
      if (generation != _generation) return;
      state = state.copyWith(
        isLoadingMore: false,
        loadMoreError: () => asApiException(e),
      );
    }
  }

  void toggleStatus(WorkOrderStatus status) {
    final next = {...state.statuses};
    if (!next.remove(status)) {
      next.add(status);
    }
    state = state.copyWith(statuses: next);
    refresh();
  }

  /// Deja solo [status] como filtro (desde el resumen) y recarga.
  void showOnly(WorkOrderStatus status) {
    state = state.copyWith(statuses: {status}, query: '');
    refresh();
  }

  void clearFilters() {
    state = state.copyWith(statuses: const {}, query: '');
    refresh();
  }

  void setQuery(String query) {
    final q = query.trim();
    if (q == state.query) return;
    state = state.copyWith(query: q.length > 100 ? q.substring(0, 100) : q);
    refresh();
  }

  void setMineOnly(bool value) {
    if (value == state.mineOnly) return;
    state = state.copyWith(mineOnly: value);
    refresh();
  }
}

final ordersListControllerProvider =
    NotifierProvider<OrdersListController, OrdersListState>(
      OrdersListController.new,
    );
