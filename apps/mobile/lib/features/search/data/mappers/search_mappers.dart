import '../../../../domain/work_order_status.dart';
import '../../domain/entities/search_entities.dart';

SearchResults searchResultsFromJson(Map<String, dynamic> j) => SearchResults(
  customers: [
    for (final c in (j['customers'] as List? ?? const []))
      CustomerHit(
        id: (c as Map)['id'] as String,
        fullName: c['fullName'] as String,
        phone: c['phone'] as String?,
      ),
  ],
  vehicles: [
    for (final v in (j['vehicles'] as List? ?? const []))
      VehicleHit(
        id: (v as Map)['id'] as String,
        plate: v['plate'] as String,
        customerName: v['customerName'] as String? ?? '',
        brand: v['brand'] as String?,
        model: v['model'] as String?,
      ),
  ],
  orders: [
    for (final o in (j['workOrders'] as List? ?? const []))
      OrderHit(
        id: (o as Map)['id'] as String,
        number: o['number'] as int,
        // Un estado desconocido (servidor más nuevo) no rompe la búsqueda.
        status:
            WorkOrderStatus.tryParse(o['status'] as String?) ??
            WorkOrderStatus.received,
        plate: o['plate'] as String,
        customerName: o['customerName'] as String? ?? '',
      ),
  ],
);
