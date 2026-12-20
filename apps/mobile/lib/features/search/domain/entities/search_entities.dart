import '../../../../domain/work_order_status.dart';

class CustomerHit {
  const CustomerHit({
    required this.id,
    required this.fullName,
    required this.phone,
  });

  final String id;
  final String fullName;
  final String? phone;
}

class VehicleHit {
  const VehicleHit({
    required this.id,
    required this.plate,
    required this.customerName,
    this.brand,
    this.model,
  });

  final String id;
  final String plate;
  final String customerName;
  final String? brand;
  final String? model;

  String get description =>
      [brand, model].whereType<String>().where((s) => s.isNotEmpty).join(' ');
}

class OrderHit {
  const OrderHit({
    required this.id,
    required this.number,
    required this.status,
    required this.plate,
    required this.customerName,
  });

  final String id;
  final int number;
  final WorkOrderStatus status;
  final String plate;
  final String customerName;
}

/// Resultado de la búsqueda global (hasta 10 por grupo, por relevancia).
class SearchResults {
  const SearchResults({
    this.customers = const [],
    this.vehicles = const [],
    this.orders = const [],
  });

  final List<CustomerHit> customers;
  final List<VehicleHit> vehicles;
  final List<OrderHit> orders;

  bool get isEmpty => customers.isEmpty && vehicles.isEmpty && orders.isEmpty;
}
