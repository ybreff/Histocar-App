import 'package:decimal/decimal.dart';

import '../entities/order_entities.dart';
import '../../../../domain/item_kind.dart';
import '../../../../domain/money.dart';

const maxItems = 200;
const maxItemDescription = 500;
final Decimal _maxQuantity = Decimal.parse('99999999.99');
final Decimal _hundred = Decimal.fromInt(100);

/// Cantidad escrita por el usuario (`1,5` o `1.5`). `null` si no es válida: > 0, hasta 2
/// decimales y ≤ 99.999.999,99.
Decimal? parseQuantity(String text) {
  final t = text.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(t)) return null;
  final d = Decimal.parse(t);
  if (d <= Decimal.zero || d > _maxQuantity) return null;
  return d;
}

int _nextKey = 0;

/// Fila editable de un trabajo. [id] es el del servidor (null = nuevo); [key] es local y estable.
class EditableItem {
  EditableItem({
    this.id,
    this.kind = ItemKind.labor,
    this.description = '',
    this.quantityText = '1',
    this.done = false,
    this.unitPriceText = '',
    this.discountText = '0',
    this.taxRateText = '0.22',
    this.partId,
    this.stockIssued = false,
    this.fromEstimate = false,
  }) : key = _nextKey++;

  factory EditableItem.fromItem(WorkOrderItem i) => EditableItem(
    id: i.id,
    kind: i.kind,
    description: i.description,
    quantityText: _quantityToText(i.quantity),
    done: i.done,
    unitPriceText: i.unitPrice == null ? '' : _decimalToText(i.unitPrice!),
    discountText: _decimalToText(_percentOf(i.discountPct ?? 0)),
    taxRateText: _taxRateToText(i.taxRate),
    partId: i.partId,
    stockIssued: i.stockIssued,
    fromEstimate: i.fromEstimate,
  );

  final String? id;
  final int key;
  ItemKind kind;
  String description;
  String quantityText;
  bool done;

  /// Precio sin IVA; vacío = sin precio (no suma). Solo lo editan los roles con `work_orders.prices`.
  String unitPriceText;

  /// Porcentaje 0..100 como texto (la API usa una fracción 0..1).
  String discountText;

  /// `0.22` · `0.1` · `0`.
  String taxRateText;

  /// Repuesto del inventario (solo ítems de repuesto); `null` = texto libre.
  String? partId;

  /// El stock de este ítem ya se descontó (lo informa la API).
  final bool stockIssued;

  /// Viene de un presupuesto aprobado: solo se puede marcar como hecho.
  final bool fromEstimate;

  bool get hasPrice => unitPriceText.trim().isNotEmpty;
}

num _percentOf(num fraction) =>
    double.parse((Decimal.parse(fraction.toString()) * _hundred).toString());

/// `1234.5` -> `1234,5`; `12.0` -> `12`.
String _decimalToText(num value) {
  final s = value.toString();
  final t = s.contains('.')
      ? s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : s;
  return t.replaceAll('.', ',');
}

String _taxRateToText(num? rate) {
  if (rate == null) return '0.22';
  if (rate == 0) return '0';
  return rate == 0.1 ? '0.1' : '0.22';
}

String _quantityToText(num q) => q
    .toStringAsFixed(2)
    .replaceFirst(RegExp(r'\.?0+$'), '')
    .replaceAll('.', ',');

class ItemError {
  const ItemError({
    this.description,
    this.quantity,
    this.unitPrice,
    this.discount,
  });

  final String? description;
  final String? quantity;
  final String? unitPrice;
  final String? discount;

  bool get hasError =>
      description != null ||
      quantity != null ||
      unitPrice != null ||
      discount != null;
}

/// Precio ≥ 0, hasta 2 decimales, ≤ 99.999.999,99. Vacío = `null` (el ítem queda sin precio).
Decimal? parsePrice(String text) {
  final t = text.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(t)) return null;
  final d = Decimal.parse(t);
  return d > maxUnitPrice ? null : d;
}

/// Descuento en porcentaje 0..100 con hasta 2 decimales.
Decimal? parseDiscount(String text) {
  final t = text.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(t)) return null;
  final d = Decimal.parse(t);
  return d > _hundred ? null : d;
}

/// Un error por fila (null = válida) y un error general (límite de filas).
({List<ItemError?> rows, String? general}) validateItems(
  List<EditableItem> items, {
  bool withPrices = false,
}) {
  final rows = [
    for (final i in items)
      () {
        // Lo del presupuesto aprobado no se edita: la API lo conserva tal cual.
        if (i.fromEstimate) return null;
        final d = i.description.trim();
        final descError = d.isEmpty
            ? 'Escribí la descripción.'
            : d.length > maxItemDescription
            ? 'Máximo $maxItemDescription caracteres.'
            : null;
        final qtyError = parseQuantity(i.quantityText) == null
            ? 'Cantidad inválida (mayor que 0, hasta 2 decimales).'
            : null;
        final priceError =
            withPrices && i.hasPrice && parsePrice(i.unitPriceText) == null
            ? 'Precio inválido (hasta 2 decimales).'
            : null;
        final discountError =
            withPrices && i.hasPrice && parseDiscount(i.discountText) == null
            ? 'El descuento va de 0 a 100.'
            : null;
        final e = ItemError(
          description: descError,
          quantity: qtyError,
          unitPrice: priceError,
          discount: discountError,
        );
        return e.hasError ? e : null;
      }(),
  ];
  final general = items.length > maxItems
      ? 'Máximo $maxItems trabajos por orden.'
      : null;
  return (rows: rows, general: general);
}

bool itemsAreValid(List<EditableItem> items, {bool withPrices = false}) {
  final v = validateItems(items, withPrices: withPrices);
  return v.general == null && v.rows.every((e) => e == null);
}

/// Cuerpo de `PUT /items`: el orden define `sortOrder`; las filas con `id` se conservan.
///
/// - [withPrices] (`work_orders.prices`): viaja el precio (`null` lo quita) y, con precio, descuento e IVA.
///   Sin el permiso la API conserva los precios existentes.
/// - [canPickParts] (módulo de inventario + `inventory.read`): viaja `partId`. Omitido conserva el
///   repuesto; `null` lo quita, y solo se manda si el ítem lo tenía o lo tiene ahora.
List<Map<String, Object?>> itemsPayload(
  List<EditableItem> items, {
  List<WorkOrderItem> original = const [],
  bool withPrices = false,
  bool canPickParts = false,
}) {
  bool hadPart(String? id) =>
      id != null && original.any((o) => o.id == id && o.partId != null);
  return [
    for (final i in items)
      {
        'id': ?i.id,
        'kind': i.kind.wire,
        'description': i.description.trim(),
        'quantity': double.parse(parseQuantity(i.quantityText)!.toString()),
        'done': i.done,
        if (canPickParts &&
            i.kind == ItemKind.part &&
            (i.partId != null || hadPart(i.id)))
          'partId': i.partId,
        if (withPrices) ...{
          'unitPrice': i.hasPrice
              ? double.parse(parsePrice(i.unitPriceText)!.toString())
              : null,
          if (i.hasPrice) ...{
            'discountPct': double.parse(
              (parseDiscount(i.discountText)! * Decimal.parse('0.01'))
                  .toString(),
            ),
            'taxRate': double.parse(i.taxRateText),
          },
        },
      },
  ];
}

/// Valores de una fila con precio listos para calcular; `null` si no tiene precio o algo no es válido.
EstimateLineInput? _lineInputOf(EditableItem i) {
  if (!i.hasPrice) return null;
  final q = parseQuantity(i.quantityText);
  final p = parsePrice(i.unitPriceText);
  final d = parseDiscount(i.discountText);
  if (q == null || p == null || d == null) return null;
  return EstimateLineInput(
    quantity: q,
    unitPrice: p,
    discountPct: d * Decimal.parse('0.01'),
    taxRate: Decimal.parse(i.taxRateText),
  );
}

/// Total de la línea (centavos); `null` sin precio o mientras la fila no sea válida.
BigInt? itemLineTotal(EditableItem i) {
  final input = _lineInputOf(i);
  if (input == null) return null;
  try {
    return calculateLine(input).lineTotal;
  } on MoneyError {
    return null;
  }
}

/// Totales en vivo de las filas con precio, con la misma función que la API. `null` si algún importe
/// no cabe (el servidor lo rechazaría). Las filas sin precio o todavía inválidas no suman.
EstimateTotals? itemsLiveTotals(List<EditableItem> items) {
  try {
    return calculateEstimate([for (final i in items) ?_lineInputOf(i)]);
  } on MoneyError {
    return null;
  }
}

/// Cantidad de filas sin precio (no suman en los totales).
int unpricedCount(List<EditableItem> items) =>
    items.where((i) => !i.hasPrice).length;

/// ¿Las filas editadas difieren de las del servidor? Con [withPrices] también cuentan precio, descuento e IVA.
bool itemsChanged(
  List<WorkOrderItem> original,
  List<EditableItem> edited, {
  bool withPrices = false,
}) {
  if (original.length != edited.length) return true;
  for (var i = 0; i < original.length; i++) {
    final o = original[i];
    final e = edited[i];
    if (o.id != e.id ||
        o.kind != e.kind ||
        o.description != e.description.trim() ||
        o.done != e.done ||
        o.partId != e.partId) {
      return true;
    }
    final q = parseQuantity(e.quantityText);
    if (q == null || double.parse(q.toString()) != o.quantity.toDouble()) {
      return true;
    }
    if (withPrices && _priceChanged(o, e)) return true;
  }
  return false;
}

bool _priceChanged(WorkOrderItem o, EditableItem e) {
  if (o.unitPrice == null || !e.hasPrice) {
    // Alguno de los dos sin precio: cambió solo si el otro sí lo tiene.
    return (o.unitPrice != null) != e.hasPrice;
  }
  final price = parsePrice(e.unitPriceText);
  final discount = parseDiscount(e.discountText);
  if (price == null || discount == null) return true;
  return double.parse(price.toString()) != o.unitPrice!.toDouble() ||
      double.parse(discount.toString()) !=
          _percentOf(o.discountPct ?? 0).toDouble() ||
      double.parse(e.taxRateText) != (o.taxRate ?? 0.22).toDouble();
}
