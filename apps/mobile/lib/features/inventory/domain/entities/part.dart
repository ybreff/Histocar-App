/// Repuesto del catálogo de inventario (`PartDto`). Solo lo que la orden necesita para elegirlo.
class Part {
  const Part({
    required this.id,
    required this.code,
    required this.name,
    required this.unit,
    required this.onHand,
    required this.active,
    this.salePrice,
    this.taxRate,
  });

  final String id;
  final String code;
  final String name;

  /// Unidad en que se cuenta y se cobra (`un`, `lt`, `kit`…): el precio es por unidad.
  final String unit;

  /// Existencia actual (puede ser negativa si el taller lo permite).
  final num onHand;
  final bool active;

  /// Precio de venta sin IVA; `null` si no lo tiene o el rol no ve precios.
  final num? salePrice;

  /// `0.22` · `0.1` · `0`.
  final num? taxRate;

  String get label => '$name ($code)';
}
