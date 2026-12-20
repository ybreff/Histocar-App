import '../../../auth/domain/entities/auth_entities.dart';
import '../../../../domain/work_order_status.dart';
import '../../../../domain/item_kind.dart';
import '../../../../domain/money.dart';

class CustomerRef {
  const CustomerRef({
    required this.id,
    required this.fullName,
    required this.phone,
  });

  final String id;
  final String fullName;
  final String? phone;
}

class VehicleRef {
  const VehicleRef({
    required this.id,
    required this.plate,
    required this.brand,
    required this.model,
    required this.year,
  });

  final String id;
  final String plate;
  final String? brand;
  final String? model;
  final int? year;

  /// `Toyota Hilux 2018` (omite lo que falte).
  String get description => [
    brand,
    model,
    year?.toString(),
  ].whereType<String>().where((s) => s.isNotEmpty).join(' ');
}

class AssigneeRef {
  const AssigneeRef({
    required this.membershipId,
    required this.fullName,
    required this.role,
  });

  final String membershipId;
  final String fullName;
  final MembershipRole? role;
}

class WorkOrderItem {
  const WorkOrderItem({
    required this.id,
    required this.kind,
    required this.description,
    required this.quantity,
    required this.done,
    required this.sortOrder,
    this.partId,
    this.fromEstimate = false,
    this.stockIssued = false,
    this.unitPrice,
    this.discountPct,
    this.taxRate,
    this.lineTotal,
  });

  final String id;
  final ItemKind kind;
  final String description;
  final num quantity;
  final bool done;
  final int sortOrder;

  /// Repuesto del inventario (solo ítems de repuesto); `null` = texto libre, sin efecto en el stock.
  final String? partId;

  /// Viene de un presupuesto aprobado: es lo que aceptó el cliente, solo se puede marcar como hecho.
  final bool fromEstimate;

  /// El stock del repuesto ya se descontó (la orden está en reparación o más allá).
  final bool stockIssued;

  /// Precio sin IVA. Solo llega con `work_orders.prices`; `null` = sin precio (no suma).
  final num? unitPrice;

  /// Fracción 0..1. Mismas reglas que [unitPrice].
  final num? discountPct;

  /// `0.22` · `0.1` · `0`. Mismas reglas que [unitPrice].
  final num? taxRate;

  /// Total de la línea con descuento e IVA, calculado en el servidor. `null` sin precio.
  final num? lineTotal;
}

/// Totales de los ítems con precio (`pricing` de la orden). Los ítems sin precio no suman.
class OrderPricing {
  const OrderPricing({
    required this.currency,
    required this.subtotal,
    required this.taxTotal,
    required this.total,
    required this.pricedItems,
    required this.unpricedItems,
  });

  final Currency currency;
  final num subtotal;
  final num taxTotal;
  final num total;
  final int pricedItems;
  final int unpricedItems;
}

class OrderSummary {
  const OrderSummary({
    required this.id,
    required this.number,
    required this.status,
    required this.vehicle,
    required this.customer,
    required this.assignee,
    required this.promisedAt,
    required this.receivedAt,
    required this.deliveredAt,
    required this.version,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final int number;
  final WorkOrderStatus status;
  final VehicleRef vehicle;
  final CustomerRef customer;
  final AssigneeRef? assignee;
  final String? promisedAt;
  final String receivedAt;
  final String? deliveredAt;
  final int version;
  final String createdAt;
  final String updatedAt;

  /// Abierta y con fecha prometida vencida.
  bool isOverdue(DateTime now) {
    final p = promisedAt;
    if (p == null || status.isTerminal) return false;
    return DateTime.parse(p).isBefore(now);
  }
}

class WorkOrderDetail extends OrderSummary {
  const WorkOrderDetail({
    required super.id,
    required super.number,
    required super.status,
    required super.vehicle,
    required super.customer,
    required super.assignee,
    required super.promisedAt,
    required super.receivedAt,
    required super.deliveredAt,
    required super.version,
    required super.createdAt,
    required super.updatedAt,
    required this.customerComplaint,
    required this.diagnosis,
    required this.publicNote,
    required this.items,
    required this.allowedTransitions,
    this.warrantyId,
    this.currency,
    this.pricing,
  });

  final String? customerComplaint;
  final String? diagnosis;
  final String? publicNote;
  final List<WorkOrderItem> items;

  /// Garantía que reclama esta orden; `null` si no es un reclamo. Una orden por garantía no lleva presupuesto.
  final String? warrantyId;

  /// Moneda de los precios. Solo llega con `work_orders.prices`.
  final Currency? currency;

  /// Totales de los ítems con precio. Solo con `work_orders.prices`; `null` si ningún ítem tiene precio.
  final OrderPricing? pricing;

  bool get isWarrantyClaim => warrantyId != null;

  /// Transiciones que la API permite desde el estado actual (autoridad; la UI no recalcula).
  final List<WorkOrderStatus> allowedTransitions;

  /// Copia con cambios (p. ej. tras guardar ítems, que devuelve ítems y versión nueva).
  WorkOrderDetail copyWith({
    List<WorkOrderItem>? items,
    int? version,
    Currency? currency,
    OrderPricing? pricing,
    bool clearPricing = false,
  }) => WorkOrderDetail(
    id: id,
    number: number,
    status: status,
    vehicle: vehicle,
    customer: customer,
    assignee: assignee,
    promisedAt: promisedAt,
    receivedAt: receivedAt,
    deliveredAt: deliveredAt,
    version: version ?? this.version,
    createdAt: createdAt,
    updatedAt: updatedAt,
    customerComplaint: customerComplaint,
    diagnosis: diagnosis,
    publicNote: publicNote,
    items: items ?? this.items,
    allowedTransitions: allowedTransitions,
    warrantyId: warrantyId,
    currency: currency ?? this.currency,
    pricing: clearPricing ? null : (pricing ?? this.pricing),
  );
}

class StatusHistoryEntry {
  const StatusHistoryEntry({
    required this.id,
    required this.fromStatus,
    required this.toStatus,
    required this.note,
    required this.publicNote,
    required this.changedByName,
    required this.changedAt,
  });

  final String id;
  final WorkOrderStatus? fromStatus;
  final WorkOrderStatus toStatus;
  final String? note;
  final String? publicNote;
  final String? changedByName;
  final String changedAt;
}

/// Respuesta de `PUT /work-orders/:id/items`: ítems nuevos y versión de la orden.
class ItemsResult {
  const ItemsResult({required this.items, required this.version, this.pricing});

  final List<WorkOrderItem> items;
  final int version;

  /// Totales actualizados (solo con `work_orders.prices`; `null` si ningún ítem tiene precio).
  final OrderPricing? pricing;
}
