/// PDF de una orden: de la orden en sí (sin precios ni diagnóstico) o el acta de recepción.
enum OrderDocument {
  order('order', '', 'Orden'),
  reception('reception', '-ingreso', 'Acta de recepción');

  const OrderDocument(this.wire, this.fileSuffix, this.label);

  final String wire;

  /// `OT-000123.pdf` / `OT-000123-ingreso.pdf`.
  final String fileSuffix;
  final String label;
}
