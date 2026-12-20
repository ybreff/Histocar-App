import '../../../../domain/work_order_status.dart';
import '../entities/order_entities.dart';
import '../../../../domain/cursor_page.dart';
import '../entities/order_requests.dart';

abstract interface class OrdersRepository {
  Future<CursorPage<OrderSummary>> list({
    WorkOrderStatus? status,
    String? assigned,
    String? q,
    String? cursor,
    String? vehicleId,
    int limit = 25,
  });

  Future<WorkOrderDetail> get(String id);

  /// `POST /work-orders`. [idempotencyKey] estable por intento: un reintento tras un corte de red
  /// devuelve la misma orden en vez de duplicarla.
  Future<CreatedOrder> create({
    required String vehicleId,
    required String customerId,
    required String idempotencyKey,
    String? complaint,
    int? mileage,
    String? promisedAt,
  });

  /// `PUT /work-orders/:id/assignee` (`null` desasigna). Requiere `work_orders.assign`.
  Future<void> assign(String id, String? membershipId);

  Future<List<StatusHistoryEntry>> history(String id);

  /// `POST /work-orders/:id/status`. Siempre con `If-Match: version`.
  Future<WorkOrderDetail> changeStatus(
    String id, {
    required WorkOrderStatus to,
    required int version,
    String? note,
    String? publicNote,
    bool approvalOverride = false,
  });

  /// `PATCH /work-orders/:id` con solo los campos cambiados (`null` = borrar). `If-Match` obligatorio.
  Future<WorkOrderDetail> update(
    String id, {
    required int version,
    required OrderPatch patch,
  });

  /// `PUT /work-orders/:id/items`: reemplazo total (los que no vienen se eliminan). [currency] solo
  /// con `work_orders.prices` (se omite para conservar la de la orden).
  Future<ItemsResult> setItems(
    String id, {
    required int version,
    required List<Map<String, Object?>> items,
    String? currency,
  });
}
