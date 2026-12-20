import 'package:decimal/decimal.dart';

import '../../../../core/i18n/formatters.dart';
import '../../../../domain/money.dart';
import '../entities/estimate_entities.dart';
import '../../../../domain/item_kind.dart';

/// Modelo del editor de presupuestos. Espejo de `apps/web/src/modules/estimates/model.ts`: los
/// números que escribe la persona viajan como texto (acepta coma o punto) y los totales en vivo se
/// calculan con la MISMA función que la API (`calculateEstimate`: BigInt, half-up por línea).

const maxEstimateItems = 200;
const maxEstimateNotes = 2000;
const maxDescription = 500;

/// IVA permitido, como texto de selector: básica 22 %, mínima 10 % y exento.
const taxRateOptions = [
  ('0.22', '22 %'),
  ('0.1', '10 %'),
  ('0', 'Exento (0 %)'),
];

int _nextKey = 0;

/// Una línea del editor.
class EditorItem {
  EditorItem({
    this.kind = ItemKind.labor,
    this.description = '',
    this.quantity = '1',
    this.unitPrice = '',
    this.discount = '0',
    this.taxRate = '0.22',
    this.optional = false,
  }) : key = _nextKey++;

  /// Clave local estable (la fila conserva su identidad al reordenar/quitar).
  final int key;
  ItemKind kind;
  String description;
  String quantity;

  /// Precio unitario SIN IVA (vacío = todavía no válido).
  String unitPrice;

  /// Porcentaje 0..100 (la API usa una fracción 0..1).
  String discount;

  /// `0.22` · `0.1` · `0`.
  String taxRate;

  /// Se conserva tal cual viene de la API (hoy todos los ítems suman).
  bool optional;

  EditorItem copy() => EditorItem(
    kind: kind,
    description: description,
    quantity: quantity,
    unitPrice: unitPrice,
    discount: discount,
    taxRate: taxRate,
    optional: optional,
  );
}

class EditorValues {
  EditorValues({
    this.currency = Currency.uyu,
    this.validUntil = '',
    this.notes = '',
    List<EditorItem>? items,
  }) : items = items ?? [];

  Currency currency;

  /// Día `YYYY-MM-DD` (hora de Montevideo) o vacío.
  String validUntil;
  String notes;
  final List<EditorItem> items;

  /// Copia profunda (las líneas son mutables).
  EditorValues copy() => EditorValues(
    currency: currency,
    validUntil: validUntil,
    notes: notes,
    items: [for (final i in items) i.copy()],
  );
}

String _decimalText(num value) {
  final s = value.toString();
  final t = s.contains('.')
      ? s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : s;
  return t.replaceAll('.', ',');
}

/// Carga el editor con un presupuesto del servidor.
EditorValues toEditorValues(Estimate e) => EditorValues(
  currency: e.currency,
  validUntil: validUntilToDay(e.validUntil),
  notes: e.notes ?? '',
  items: [
    for (final i in e.items)
      EditorItem(
        kind: i.kind,
        description: i.description,
        quantity: _decimalText(i.quantity),
        unitPrice: _decimalText(i.unitPrice),
        discount: _decimalText(
          double.parse(
            (Decimal.parse(i.discountPct.toString()) * Decimal.fromInt(100))
                .toString(),
          ),
        ),
        taxRate: _taxText(i.taxRate),
        optional: i.optional,
      ),
  ],
);

String _taxText(num rate) {
  if (rate == 0) return '0';
  return rate == 0.1 ? '0.1' : '0.22';
}

/// La vigencia es un día: vale hasta el final de ese día en Montevideo (UTC-3).
String dayToValidUntil(String day) =>
    DateTime.parse('${day}T23:59:59-03:00').toUtc().toIso8601String();

/// Día `YYYY-MM-DD` (Montevideo) de un instante ISO; vacío si no hay.
String validUntilToDay(String? iso) {
  if (iso == null) return '';
  final d = toWorkshopTime(DateTime.parse(iso));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

Decimal? _parse(String text, {required int maxDecimals}) {
  final t = text.trim().replaceAll(',', '.');
  if (!RegExp('^\\d+(\\.\\d{1,$maxDecimals})?\$').hasMatch(t)) return null;
  return Decimal.parse(t);
}

/// Cantidad > 0, hasta 2 decimales, ≤ 99.999,99.
Decimal? parseItemQuantity(String text) {
  final d = _parse(text, maxDecimals: 2);
  return (d == null || d <= Decimal.zero || d > maxItemQuantity) ? null : d;
}

/// Precio ≥ 0, hasta 2 decimales, ≤ 99.999.999,99. Vacío = inválido.
Decimal? parseUnitPrice(String text) {
  final d = _parse(text, maxDecimals: 2);
  return (d == null || d > maxUnitPrice) ? null : d;
}

/// Descuento en porcentaje 0..100 con hasta 2 decimales.
Decimal? parseDiscountPercent(String text) {
  final d = _parse(text, maxDecimals: 2);
  return (d == null || d > Decimal.fromInt(100)) ? null : d;
}

/// Valores de una línea listos para calcular, o `null` si algún campo todavía no es válido.
EstimateLineInput? lineInputOf(EditorItem item) {
  final q = parseItemQuantity(item.quantity);
  final p = parseUnitPrice(item.unitPrice);
  final d = parseDiscountPercent(item.discount);
  if (q == null || p == null || d == null) return null;
  return EstimateLineInput(
    quantity: q,
    unitPrice: p,
    discountPct:
        d * Decimal.parse('0.01'), // % → fracción, exacto (≤ 4 decimales)
    taxRate: Decimal.parse(item.taxRate),
  );
}

/// Total de la línea (centavos) para mostrar junto al formulario; `null` mientras no sea válida.
BigInt? lineTotalOf(EditorItem item) {
  final input = lineInputOf(item);
  if (input == null) return null;
  try {
    return calculateLine(input).lineTotal;
  } on MoneyError {
    return null;
  }
}

/// Totales en vivo con la misma función que la API. Las líneas todavía inválidas no suman; `null`
/// si algún importe no cabe (el servidor lo rechazaría).
EstimateTotals? liveTotals(List<EditorItem> items) {
  try {
    return calculateEstimate([
      for (final i in items)
        lineInputOf(i) ??
            EstimateLineInput(
              quantity: Decimal.one,
              unitPrice: Decimal.zero,
              taxRate: Decimal.zero,
            ),
    ]);
  } on MoneyError {
    return null;
  }
}

class ItemErrors {
  const ItemErrors({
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

class EditorErrors {
  const EditorErrors({
    this.validUntil,
    this.notes,
    this.items,
    this.rows = const [],
  });

  final String? validUntil;
  final String? notes;

  /// Error general de líneas (demasiadas).
  final String? items;
  final List<ItemErrors?> rows;

  bool get isValid =>
      validUntil == null &&
      notes == null &&
      items == null &&
      rows.every((r) => r == null);
}

EditorErrors validateEditor(EditorValues v, {DateTime? now}) {
  String? validUntil;
  if (v.validUntil.isNotEmpty) {
    final ok = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v.validUntil);
    if (!ok ||
        !DateTime.parse(dayToValidUntil(v.validUntil))
            .isAfter((now ?? DateTime.now()).toUtc())) {
      validUntil = 'La fecha de vencimiento tiene que ser futura.';
    }
  }
  final rows = [
    for (final i in v.items)
      () {
        final desc = i.description.trim();
        final e = ItemErrors(
          description: desc.isEmpty
              ? 'Escribí una descripción.'
              : desc.length > maxDescription
              ? 'Usá como máximo 500 caracteres.'
              : null,
          quantity: parseItemQuantity(i.quantity) == null
              ? 'Cantidad inválida: mayor que 0, con hasta 2 decimales.'
              : null,
          unitPrice: parseUnitPrice(i.unitPrice) == null
              ? 'Precio inválido.'
              : null,
          discount: parseDiscountPercent(i.discount) == null
              ? 'El descuento va de 0 a 100.'
              : null,
        );
        return e.hasError ? e : null;
      }(),
  ];
  return EditorErrors(
    validUntil: validUntil,
    notes: v.notes.trim().length > maxEstimateNotes
        ? 'Usá como máximo 2000 caracteres.'
        : null,
    items: v.items.length > maxEstimateItems ? 'Máximo 200 líneas.' : null,
    rows: rows,
  );
}

double _num(Decimal d) => double.parse(d.toString());

/// Cuerpo de `PUT /estimates/:id`. Lanza si alguna línea no es válida (validar antes).
Map<String, Object?> toUpdateBody(EditorValues v) => {
  'currency': v.currency.code,
  'validUntil': v.validUntil.isEmpty ? null : dayToValidUntil(v.validUntil),
  'notes': v.notes.trim().isEmpty ? null : v.notes.trim(),
  'items': [
    for (final i in v.items)
      () {
        final input = lineInputOf(i);
        if (input == null) throw StateError('Línea inválida');
        return {
          'kind': i.kind.wire,
          'description': i.description.trim(),
          'quantity': _num(input.quantity),
          'unitPrice': _num(input.unitPrice),
          'discountPct': _num(input.discountPct ?? Decimal.zero),
          'taxRate': _num(input.taxRate ?? defaultTaxRate),
          'optional': i.optional,
        };
      }(),
  ],
};

/// ¿Dos estados del editor tienen el mismo contenido? (para saber si hay cambios sin guardar)
bool sameEditorContent(EditorValues a, EditorValues b) {
  if (a.currency != b.currency ||
      a.validUntil != b.validUntil ||
      a.notes.trim() != b.notes.trim() ||
      a.items.length != b.items.length) {
    return false;
  }
  for (var i = 0; i < a.items.length; i++) {
    final x = a.items[i];
    final y = b.items[i];
    if (x.kind != y.kind ||
        x.description.trim() != y.description.trim() ||
        _norm(x.quantity) != _norm(y.quantity) ||
        _norm(x.unitPrice) != _norm(y.unitPrice) ||
        _norm(x.discount) != _norm(y.discount) ||
        x.taxRate != y.taxRate ||
        x.optional != y.optional) {
      return false;
    }
  }
  return true;
}

String _norm(String t) => t.trim().replaceAll(',', '.');
