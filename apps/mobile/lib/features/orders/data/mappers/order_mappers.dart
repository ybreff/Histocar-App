import '../../../auth/domain/entities/auth_entities.dart';
import '../../../../domain/work_order_status.dart';
import '../../domain/entities/order_entities.dart';
import '../../../../domain/item_kind.dart';
import '../../../../domain/money.dart';

CustomerRef customerRefFromJson(Map<String, dynamic> j) => CustomerRef(
  id: j['id'] as String,
  fullName: j['fullName'] as String,
  phone: j['phone'] as String?,
);

VehicleRef vehicleRefFromJson(Map<String, dynamic> j) => VehicleRef(
  id: j['id'] as String,
  plate: j['plate'] as String,
  brand: j['brand'] as String?,
  model: j['model'] as String?,
  year: j['year'] as int?,
);

AssigneeRef assigneeRefFromJson(Map<String, dynamic> j) => AssigneeRef(
  membershipId: j['membershipId'] as String,
  fullName: j['fullName'] as String,
  role: MembershipRole.tryParse(j['role'] as String?),
);

WorkOrderItem workOrderItemFromJson(Map<String, dynamic> j) => WorkOrderItem(
  id: j['id'] as String,
  kind: ItemKind.parse(j['kind'] as String?),
  description: j['description'] as String,
  quantity: j['quantity'] as num,
  done: j['done'] as bool,
  sortOrder: j['sortOrder'] as int,
  partId: j['partId'] as String?,
  fromEstimate: j['fromEstimate'] as bool? ?? false,
  stockIssued: j['stockIssued'] as bool? ?? false,
  unitPrice: j['unitPrice'] as num?,
  discountPct: j['discountPct'] as num?,
  taxRate: j['taxRate'] as num?,
  lineTotal: j['lineTotal'] as num?,
);

/// `pricing` de la orden o de la respuesta de ítems; `null` sin permiso de precios o sin ítems con precio.
OrderPricing? orderPricingFromJson(Object? raw) {
  if (raw is! Map<String, dynamic>) return null;
  return OrderPricing(
    currency: Currency.parse(raw['currency'] as String?),
    subtotal: raw['subtotal'] as num,
    taxTotal: raw['taxTotal'] as num,
    total: raw['total'] as num,
    pricedItems: raw['pricedItems'] as int,
    unpricedItems: raw['unpricedItems'] as int,
  );
}

OrderSummary orderSummaryFromJson(Map<String, dynamic> j) => OrderSummary(
  id: j['id'] as String,
  number: j['number'] as int,
  // Un estado desconocido (servidor más nuevo que la app) se trata como recibido para no romper la lista.
  status:
      WorkOrderStatus.tryParse(j['status'] as String?) ??
      WorkOrderStatus.received,
  vehicle: vehicleRefFromJson(j['vehicle'] as Map<String, dynamic>),
  customer: customerRefFromJson(j['customer'] as Map<String, dynamic>),
  assignee: j['assignee'] == null
      ? null
      : assigneeRefFromJson(j['assignee'] as Map<String, dynamic>),
  promisedAt: j['promisedAt'] as String?,
  receivedAt: j['receivedAt'] as String,
  deliveredAt: j['deliveredAt'] as String?,
  version: j['version'] as int,
  createdAt: j['createdAt'] as String,
  updatedAt: j['updatedAt'] as String,
);

WorkOrderDetail workOrderDetailFromJson(Map<String, dynamic> j) {
  final s = orderSummaryFromJson(j);
  return WorkOrderDetail(
    id: s.id,
    number: s.number,
    status: s.status,
    vehicle: s.vehicle,
    customer: s.customer,
    assignee: s.assignee,
    promisedAt: s.promisedAt,
    receivedAt: s.receivedAt,
    deliveredAt: s.deliveredAt,
    version: s.version,
    createdAt: s.createdAt,
    updatedAt: s.updatedAt,
    customerComplaint: j['customerComplaint'] as String?,
    diagnosis: j['diagnosis'] as String?,
    publicNote: j['publicNote'] as String?,
    items: [
      for (final i in (j['items'] as List? ?? const []))
        workOrderItemFromJson(i as Map<String, dynamic>),
    ],
    allowedTransitions: [
      for (final t in (j['allowedTransitions'] as List? ?? const []))
        ?WorkOrderStatus.tryParse(t as String?),
    ],
    warrantyId: j['warrantyId'] as String?,
    currency: j['currency'] == null
        ? null
        : Currency.parse(j['currency'] as String?),
    pricing: orderPricingFromJson(j['pricing']),
  );
}

StatusHistoryEntry statusHistoryEntryFromJson(Map<String, dynamic> j) =>
    StatusHistoryEntry(
      id: j['id'] as String,
      fromStatus: WorkOrderStatus.tryParse(j['fromStatus'] as String?),
      toStatus:
          WorkOrderStatus.tryParse(j['toStatus'] as String?) ??
          WorkOrderStatus.received,
      note: j['note'] as String?,
      publicNote: j['publicNote'] as String?,
      changedByName:
          (j['changedBy'] as Map<String, dynamic>?)?['fullName'] as String?,
      changedAt: j['changedAt'] as String,
    );

ItemsResult itemsResultFromJson(Map<String, dynamic> j) => ItemsResult(
  items: [
    for (final i in j['items'] as List)
      workOrderItemFromJson(i as Map<String, dynamic>),
  ],
  version: j['version'] as int,
  pricing: orderPricingFromJson(j['pricing']),
);
