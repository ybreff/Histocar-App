import 'order_entities.dart';

/// Orden recién creada + avisos (`MILEAGE_DECREASED`).
class CreatedOrder {
  const CreatedOrder({required this.order, required this.warnings});

  final WorkOrderDetail order;
  final List<String> warnings;

  bool get mileageDecreased => warnings.contains('MILEAGE_DECREASED');
}

/// Campos a modificar de la orden. Una clave con valor `null` borra el campo en el servidor.
class OrderPatch {
  const OrderPatch(this.fields);

  final Map<String, Object?> fields;

  bool get isEmpty => fields.isEmpty;
}
