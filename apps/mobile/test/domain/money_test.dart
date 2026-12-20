import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/domain/money.dart';

import 'fixtures.dart';

Decimal _d(Object v) => Decimal.parse(v.toString());

EstimateLineInput _input(Map<String, dynamic> m) => EstimateLineInput(
  quantity: _d(m['quantity']!),
  unitPrice: _d(m['unitPrice']!),
  discountPct: m['discountPct'] == null ? null : _d(m['discountPct']!),
  taxRate: m['taxRate'] == null ? null : _d(m['taxRate']!),
);

Map<String, String> _lineOut(EstimateLineAmounts l) => {
  'lineSubtotal': moneyString(l.lineSubtotal),
  'lineTax': moneyString(l.lineTax),
  'lineTotal': moneyString(l.lineTotal),
};

String _codeWire(MoneyErrorCode c) => switch (c) {
  MoneyErrorCode.invalidAmount => 'INVALID_AMOUNT',
  MoneyErrorCode.outOfRange => 'OUT_OF_RANGE',
};

void main() {
  final fx = loadFixture('money.json') as Map<String, dynamic>;

  test('calculateLine coincide con el contrato (incluye errores)', () {
    for (final c in (fx['lines'] as List).cast<Map<String, dynamic>>()) {
      final input = c['input'] as Map<String, dynamic>;
      final r = c['result'] as Map<String, dynamic>;
      if (r['ok'] == true) {
        expect(_lineOut(calculateLine(_input(input))), {
          'lineSubtotal': r['lineSubtotal'],
          'lineTax': r['lineTax'],
          'lineTotal': r['lineTotal'],
        }, reason: '$input');
      } else {
        expect(
          () => calculateLine(_input(input)),
          throwsA(
            isA<MoneyError>().having(
              (e) => _codeWire(e.code),
              'code',
              r['code'],
            ),
          ),
          reason: '$input',
        );
      }
    }
  });

  test('calculateEstimate coincide con el contrato', () {
    for (final c in (fx['estimates'] as List).cast<Map<String, dynamic>>()) {
      final items = (c['items'] as List)
          .cast<Map<String, dynamic>>()
          .map(_input)
          .toList();
      final r = c['result'] as Map<String, dynamic>;
      if (r['ok'] == true) {
        final t = calculateEstimate(items);
        expect(
          t.lines.map(_lineOut).toList(),
          (r['lines'] as List).cast<Map<String, dynamic>>(),
        );
        expect(moneyString(t.subtotal), r['subtotal']);
        expect(moneyString(t.taxTotal), r['taxTotal']);
        expect(moneyString(t.total), r['total']);
        expect(t.total, t.subtotal + t.taxTotal);
      } else {
        expect(
          () => calculateEstimate(items),
          throwsA(
            isA<MoneyError>().having(
              (e) => _codeWire(e.code),
              'code',
              r['code'],
            ),
          ),
        );
      }
    }
  });

  test('formatMoney coincide con el contrato', () {
    for (final c in (fx['format'] as List).cast<Map<String, dynamic>>()) {
      final cents = BigInt.parse((c['amount'] as String).replaceAll('.', ''));
      final currency = Currency.values.firstWhere(
        (x) => x.code == c['currency'],
      );
      expect(formatMoney(cents, currency), c['text']);
    }
  });

  test('el total no usa coma flotante: 0,1 + 0,2 exacto', () {
    final t = calculateEstimate([
      EstimateLineInput(
        quantity: _d(1),
        unitPrice: _d('0.10'),
        taxRate: Decimal.zero,
      ),
      EstimateLineInput(
        quantity: _d(1),
        unitPrice: _d('0.20'),
        taxRate: Decimal.zero,
      ),
    ]);
    expect(moneyString(t.total), '0.30');
  });
}
