import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../domain/money.dart';
import '../../../../domain/work_order_status.dart';
import '../../domain/entities/order_entities.dart';
import 'orders_list_controller.dart';
import '../../domain/entities/order_requests.dart';
import '../../domain/repositories/orders_repository.dart';

/// Detalle de una orden y sus escrituras. Cada escritura usa la versión vigente (`If-Match`) y,
/// al terminar, deja el estado con la respuesta del servidor (sin volver a pedirla).
/// `autoDispose`: se vuelve a pedir al reabrir la pantalla.
class OrderDetailNotifier extends AsyncNotifier<WorkOrderDetail> {
  OrderDetailNotifier(this.orderId);

  final String orderId;

  OrdersRepository get _repo => ref.read(ordersRepositoryProvider);

  @override
  Future<WorkOrderDetail> build() =>
      ref.watch(ordersRepositoryProvider).get(orderId);

  /// Vuelve a pedir la orden conservando el dato anterior mientras carga.
  Future<void> reload() async {
    ref.invalidateSelf(asReload: true);
    ref.invalidate(orderHistoryProvider(orderId));
    try {
      await future;
    } catch (_) {
      // El error queda en el estado del provider.
    }
  }

  int get _version => state.requireValue.version;

  Future<void> changeStatus(
    WorkOrderStatus to, {
    String? note,
    String? publicNote,
    bool approvalOverride = false,
  }) async {
    final updated = await _repo.changeStatus(
      orderId,
      to: to,
      version: _version,
      note: note,
      publicNote: publicNote,
      approvalOverride: approvalOverride,
    );
    state = AsyncData(updated);
    ref.invalidate(orderHistoryProvider(orderId));
    // La lista (y su filtro por estado) puede haber cambiado.
    ref.read(ordersListControllerProvider.notifier).refresh();
  }

  Future<void> saveSummary(OrderPatch patch) async {
    final updated = await _repo.update(
      orderId,
      version: _version,
      patch: patch,
    );
    state = AsyncData(updated);
  }

  Future<void> saveItems(
    List<Map<String, Object?>> items, {
    Currency? currency,
  }) async {
    final current = state.requireValue;
    final result = await _repo.setItems(
      orderId,
      version: current.version,
      items: items,
      currency: currency?.code,
    );
    state = AsyncData(
      current.copyWith(
        items: result.items,
        version: result.version,
        currency: currency,
        pricing: result.pricing,
        clearPricing: result.pricing == null,
      ),
    );
  }
}

final orderDetailProvider = AsyncNotifierProvider.autoDispose
    .family<OrderDetailNotifier, WorkOrderDetail, String>(
      OrderDetailNotifier.new,
    );

final orderHistoryProvider = FutureProvider.autoDispose
    .family<List<StatusHistoryEntry>, String>(
      (ref, id) => ref.watch(ordersRepositoryProvider).history(id),
    );

/// Secciones de la orden con cambios sin guardar (`summary`, `items`). Sirve para avisar al salir.
class DraftDirtyNotifier extends Notifier<Set<String>> {
  DraftDirtyNotifier(this.orderId);

  final String orderId;

  @override
  Set<String> build() => const {};

  void set(String section, {required bool dirty}) {
    if (state.contains(section) == dirty) return;
    state = dirty ? {...state, section} : ({...state}..remove(section));
  }
}

final draftDirtyProvider = NotifierProvider.autoDispose
    .family<DraftDirtyNotifier, Set<String>, String>(DraftDirtyNotifier.new);
