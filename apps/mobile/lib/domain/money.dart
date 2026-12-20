import 'package:decimal/decimal.dart';

/// Cálculo de presupuestos. Espejo de `contracts/src/estimates/money.ts` (ADR-010):
/// aritmética entera exacta (`BigInt`), half-up por línea, totales = suma de líneas redondeadas.
/// Nunca usar `double` para dinero.
///
///   bruto        = cantidad x precio
///   lineSubtotal = half_up_2(bruto x (1 - descuento))
///   lineTax      = half_up_2(lineSubtotal x IVA)       (sobre el subtotal ya redondeado)
///   lineTotal    = lineSubtotal + lineTax
///   totales      = suma de líneas ya redondeadas

/// Tasas de IVA permitidas: básica 22 %, mínima 10 % y exento 0 %.
final List<Decimal> taxRates = [
  Decimal.parse('0.22'),
  Decimal.parse('0.1'),
  Decimal.zero,
];
final Decimal defaultTaxRate = Decimal.parse('0.22');

final Decimal maxItemQuantity = Decimal.parse('99999.99');
final Decimal maxUnitPrice = Decimal.parse('99999999.99');
final BigInt _maxAmountCents = BigInt.parse(
  '99999999999999',
); // 999_999_999_999.99 en centavos

enum MoneyErrorCode { invalidAmount, outOfRange }

class MoneyError implements Exception {
  const MoneyError(this.code, this.message, [this.lineIndex]);

  final MoneyErrorCode code;
  final String message;
  final int? lineIndex;

  @override
  String toString() => 'MoneyError($code, $message, line=$lineIndex)';
}

class EstimateLineInput {
  const EstimateLineInput({
    required this.quantity,
    required this.unitPrice,
    this.discountPct,
    this.taxRate,
  });

  /// Hasta 2 decimales.
  final Decimal quantity;

  /// Precio unitario SIN IVA, hasta 2 decimales.
  final Decimal unitPrice;

  /// Fracción 0..1 con hasta 4 decimales (0,1 = 10 %). Por defecto 0.
  final Decimal? discountPct;

  /// 0,22 · 0,10 · 0. Por defecto 0,22.
  final Decimal? taxRate;
}

/// Importes de una línea, en centavos.
class EstimateLineAmounts {
  const EstimateLineAmounts(this.lineSubtotal, this.lineTax, this.lineTotal);

  final BigInt lineSubtotal;
  final BigInt lineTax;
  final BigInt lineTotal;
}

class EstimateTotals {
  const EstimateTotals({
    required this.lines,
    required this.subtotal,
    required this.taxTotal,
    required this.total,
  });

  final List<EstimateLineAmounts> lines;
  final BigInt subtotal;
  final BigInt taxTotal;
  final BigInt total;
}

BigInt _pow10(int n) => BigInt.from(10).pow(n);

/// Entero escalado exacto; rechaza más decimales de los permitidos o negativos.
BigInt _toScaled(Decimal value, int decimals, String label, int? lineIndex) {
  if (value < Decimal.zero) {
    throw MoneyError(
      MoneyErrorCode.invalidAmount,
      '$label: no puede ser negativo.',
      lineIndex,
    );
  }
  final scaled = value * Decimal.fromBigInt(_pow10(decimals));
  if (!scaled.isInteger) {
    throw MoneyError(
      MoneyErrorCode.invalidAmount,
      '$label: admite hasta $decimals decimales.',
      lineIndex,
    );
  }
  return scaled.toBigInt();
}

/// `n / d` half-up (solo no negativos).
BigInt _divRoundHalfUp(BigInt n, BigInt d) =>
    (BigInt.two * n + d) ~/ (BigInt.two * d);

void _assertAmount(BigInt cents, String label, [int? lineIndex]) {
  if (cents > _maxAmountCents) {
    throw MoneyError(
      MoneyErrorCode.outOfRange,
      '$label: supera el máximo permitido.',
      lineIndex,
    );
  }
}

EstimateLineAmounts _line(EstimateLineInput input, [int? lineIndex]) {
  final discount = input.discountPct ?? Decimal.zero;
  final taxRate = input.taxRate ?? defaultTaxRate;
  if (!(input.quantity > Decimal.zero)) {
    throw MoneyError(
      MoneyErrorCode.invalidAmount,
      'Cantidad: debe ser mayor que 0.',
      lineIndex,
    );
  }
  if (input.quantity > maxItemQuantity || input.unitPrice > maxUnitPrice) {
    throw MoneyError(
      MoneyErrorCode.outOfRange,
      'Cantidad o precio fuera de rango.',
      lineIndex,
    );
  }
  if (discount < Decimal.zero || discount > Decimal.one) {
    throw MoneyError(
      MoneyErrorCode.invalidAmount,
      'Descuento: debe estar entre 0 y 1.',
      lineIndex,
    );
  }
  if (!taxRates.contains(taxRate)) {
    throw MoneyError(
      MoneyErrorCode.invalidAmount,
      'IVA: tasa no permitida ($taxRate).',
      lineIndex,
    );
  }
  final qty = _toScaled(input.quantity, 2, 'Cantidad', lineIndex);
  final price = _toScaled(input.unitPrice, 2, 'Precio unitario', lineIndex);
  final disc = _toScaled(discount, 4, 'Descuento', lineIndex);
  final rate = _toScaled(taxRate, 4, 'IVA', lineIndex);

  final gross = qty * price; // escala 4
  final net = gross * (_pow10(4) - disc); // escala 8
  final lineSubtotal = _divRoundHalfUp(net, _pow10(6)); // -> escala 2
  final lineTax = _divRoundHalfUp(
    lineSubtotal * rate,
    _pow10(4),
  ); // escala 6 -> 2
  final lineTotal = lineSubtotal + lineTax;
  _assertAmount(lineTotal, 'Total de la línea', lineIndex);
  return EstimateLineAmounts(lineSubtotal, lineTax, lineTotal);
}

EstimateLineAmounts calculateLine(EstimateLineInput input) => _line(input);

/// Importes por línea y totales. Lanza [MoneyError] ante un valor inválido.
EstimateTotals calculateEstimate(List<EstimateLineInput> items) {
  var subtotal = BigInt.zero;
  var taxTotal = BigInt.zero;
  final lines = <EstimateLineAmounts>[];
  for (var i = 0; i < items.length; i++) {
    final c = _line(items[i], i);
    subtotal += c.lineSubtotal;
    taxTotal += c.lineTax;
    lines.add(c);
  }
  final total = subtotal + taxTotal;
  _assertAmount(subtotal, 'Subtotal');
  _assertAmount(total, 'Total');
  return EstimateTotals(
    lines: lines,
    subtotal: subtotal,
    taxTotal: taxTotal,
    total: total,
  );
}

enum Currency {
  uyu('UYU', r'$', 'Pesos uruguayos (UYU)'),
  usd('USD', r'US$', 'Dólares (USD)');

  const Currency(this.code, this.symbol, this.label);

  final String code;
  final String symbol;

  /// Nombre para selectores y avisos.
  final String label;

  static Currency parse(String? code) =>
      values.firstWhere((c) => c.code == code, orElse: () => Currency.uyu);
}

/// Importe que manda la API (`1234.5`) -> centavos exactos (`123450`).
BigInt centsFromAmount(num amount) => BigInt.from((amount * 100).round());

/// `123450` -> `"1234.50"` (forma textual fija, igual a `moneyString` del contrato).
String moneyString(BigInt cents) {
  final s = cents.abs().toString().padLeft(3, '0');
  final sign = cents.isNegative ? '-' : '';
  return '$sign${s.substring(0, s.length - 2)}.${s.substring(s.length - 2)}';
}

/// `123456750`, UYU -> `$ 1.234.567,50`. Determinista (no depende de ICU).
String formatMoney(BigInt cents, Currency currency) {
  final s = cents.abs().toString().padLeft(3, '0');
  final intPart = s.substring(0, s.length - 2);
  final frac = s.substring(s.length - 2);
  final grouped = intPart.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return '${cents.isNegative ? '-' : ''}${currency.symbol} $grouped,$frac';
}

/// `0.22` -> `22 %`.
String formatTaxRate(Decimal rate) =>
    '${(rate * Decimal.fromInt(100)).round().toBigInt()} %';
