import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/domain/money.dart';
import 'package:gestiontm_mobile/features/estimates/domain/logic/estimate_editor_model.dart';

import '../../support/estimate_fakes.dart';
import '../domain_fixtures_reader.dart';

import 'package:gestiontm_mobile/domain/item_kind.dart';
import 'package:gestiontm_mobile/features/estimates/data/mappers/estimate_mappers.dart';

EditorItem item({
  String description = 'Cambio de aceite',
  String quantity = '1',
  String unitPrice = '100',
  String discount = '0',
  String tax = '0.22',
  ItemKind kind = ItemKind.labor,
}) => EditorItem(
  kind: kind,
  description: description,
  quantity: quantity,
  unitPrice: unitPrice,
  discount: discount,
  taxRate: tax,
);

String money(BigInt? c) => c == null ? 'null' : moneyString(c);

void main() {
  group('campos numéricos', () {
    test('cantidad: coma o punto, > 0, hasta 2 decimales, ≤ 99.999,99', () {
      expect(parseItemQuantity('1,5'), Decimal.parse('1.5'));
      expect(parseItemQuantity(' 2.25 '), Decimal.parse('2.25'));
      expect(parseItemQuantity('99999.99'), Decimal.parse('99999.99'));
      for (final bad in [
        '',
        '0',
        '0,00',
        '-1',
        '1,234',
        'abc',
        '100000',
        '1,5,2',
      ]) {
        expect(parseItemQuantity(bad), isNull, reason: bad);
      }
    });

    test('precio: ≥ 0, hasta 2 decimales, vacío inválido', () {
      expect(parseUnitPrice('0'), Decimal.zero);
      expect(parseUnitPrice('1234,56'), Decimal.parse('1234.56'));
      expect(parseUnitPrice('99999999.99'), Decimal.parse('99999999.99'));
      for (final bad in ['', '-1', '1,234', 'x', '100000000']) {
        expect(parseUnitPrice(bad), isNull, reason: bad);
      }
    });

    test('descuento: 0..100 con hasta 2 decimales', () {
      expect(parseDiscountPercent('0'), Decimal.zero);
      expect(parseDiscountPercent('12,5'), Decimal.parse('12.5'));
      expect(parseDiscountPercent('100'), Decimal.fromInt(100));
      for (final bad in ['', '100,01', '-1', '1,234', 'x']) {
        expect(parseDiscountPercent(bad), isNull, reason: bad);
      }
    });
  });

  group('totales en vivo', () {
    test('una línea: 2 × 1234,56 con 10 % de descuento y 22 % de IVA (redondeo half-up por línea)', () {
      final it = item(quantity: '2', unitPrice: '1234,56', discount: '10');
      // bruto 2469,12 − 10 % = 2222,208 → 2222,21; IVA 22 % = 488,8862 → 488,89; total 2711,10
      expect(money(lineTotalOf(it)), '2711.10');
    });

    test('suma las líneas ya redondeadas', () {
      final t = liveTotals([
        item(unitPrice: '0,15', tax: '0.1'),
        item(unitPrice: '0,05', tax: '0.1'),
      ])!;
      expect(moneyString(t.subtotal), '0.20');
      // IVA por línea, half-up: 0,015→0,02 y 0,005→0,01.
      expect(moneyString(t.taxTotal), '0.03');
    });

    test('una línea todavía inválida no suma ni rompe el total', () {
      final t = liveTotals([item(unitPrice: '100'), item(unitPrice: '')])!;
      expect(moneyString(t.total), '122.00');
      expect(lineTotalOf(item(unitPrice: '')), isNull);
    });

    test(
      'sin líneas, total 0',
      () => expect(moneyString(liveTotals([])!.total), '0.00'),
    );

    test(
      'un importe fuera de rango devuelve null (el servidor lo rechazaría)',
      () {
        final big = item(quantity: '99999,99', unitPrice: '99999999,99');
        expect(
          liveTotals([
            big,
            big,
            big,
            big,
            big,
            big,
            big,
            big,
            big,
            big,
            big,
            big,
          ]),
          isNull,
        );
      },
    );

    test('COINCIDE con el contrato TypeScript por la ruta texto → cálculo', () {
      final fx = loadFixture('money.json') as Map<String, dynamic>;
      var checked = 0;
      for (final c in (fx['estimates'] as List).cast<Map<String, dynamic>>()) {
        final r = c['result'] as Map<String, dynamic>;
        if (r['ok'] != true) continue;
        final items = [
          for (final l in (c['items'] as List).cast<Map<String, dynamic>>())
            item(
              quantity: '${l['quantity']}',
              unitPrice: '${l['unitPrice']}',
              discount:
                  ((Decimal.parse('${l['discountPct'] ?? 0}')) *
                          Decimal.fromInt(100))
                      .toString(),
              tax: '${l['taxRate'] ?? 0.22}',
            ),
        ];
        final t = liveTotals(items)!;
        expect(moneyString(t.subtotal), r['subtotal'], reason: '$c');
        expect(moneyString(t.taxTotal), r['taxTotal'], reason: '$c');
        expect(moneyString(t.total), r['total'], reason: '$c');
        for (var i = 0; i < items.length; i++) {
          expect(
            money(lineTotalOf(items[i])),
            (r['lines'] as List)[i]['lineTotal'],
            reason: '$c línea $i',
          );
        }
        checked++;
      }
      expect(checked, greaterThan(2));
    });
  });

  group('validación', () {
    final now = DateTime.utc(2026, 12, 5, 15);

    test('línea válida y errores por campo', () {
      final v = EditorValues(
        items: [
          item(),
          item(description: ' ', quantity: '0', unitPrice: '', discount: '101'),
        ],
      );
      final e = validateEditor(v, now: now);
      expect(e.rows[0], isNull);
      expect(e.rows[1]!.description, 'Escribí una descripción.');
      expect(e.rows[1]!.quantity, contains('Cantidad inválida'));
      expect(e.rows[1]!.unitPrice, 'Precio inválido.');
      expect(e.rows[1]!.discount, 'El descuento va de 0 a 100.');
      expect(e.isValid, isFalse);
    });

    test('vigencia futura; pasada es error; vacía es válida', () {
      expect(
        validateEditor(
          EditorValues(validUntil: '2026-12-06'),
          now: now,
        ).validUntil,
        isNull,
      );
      expect(
        validateEditor(
          EditorValues(validUntil: '2026-12-04'),
          now: now,
        ).validUntil,
        contains('futura'),
      );
      expect(validateEditor(EditorValues(), now: now).isValid, isTrue);
      // El mismo día de hoy vale hasta las 23:59 de Montevideo.
      expect(
        validateEditor(
          EditorValues(validUntil: '2026-12-05'),
          now: now,
        ).validUntil,
        isNull,
      );
    });

    test('notas ≤ 2000, descripción ≤ 500 y máximo 200 líneas', () {
      expect(
        validateEditor(EditorValues(notes: 'a' * 2001), now: now).notes,
        isNotNull,
      );
      expect(
        validateEditor(EditorValues(notes: 'a' * 2000), now: now).notes,
        isNull,
      );
      expect(
        validateEditor(
          EditorValues(items: [item(description: 'a' * 501)]),
          now: now,
        ).rows[0]!.description,
        isNotNull,
      );
      final many = EditorValues(items: [for (var i = 0; i < 201; i++) item()]);
      expect(validateEditor(many, now: now).items, 'Máximo 200 líneas.');
    });
  });

  group('vigencia (día de Montevideo)', () {
    test('un día vale hasta el final de ese día en Montevideo', () {
      expect(dayToValidUntil('2026-12-05'), '2026-12-06T02:59:59.000Z');
    });

    test('ida y vuelta, incluso cerca de medianoche UTC', () {
      expect(validUntilToDay('2026-12-06T02:59:59.000Z'), '2026-12-05');
      expect(validUntilToDay(dayToValidUntil('2026-03-01')), '2026-03-01');
      expect(validUntilToDay(null), '');
    });
  });

  group('cuerpo del PUT', () {
    test('números como números, descuento en fracción, notas vacías = null, vigencia ISO', () {
      final v = EditorValues(
        currency: Currency.usd,
        validUntil: '2026-12-31',
        notes: '   ',
        items: [
          item(
            description: '  Filtro  ',
            quantity: '2,5',
            unitPrice: '10,5',
            discount: '12,5',
            tax: '0.1',
            kind: ItemKind.part,
          ),
        ],
      );
      final b = toUpdateBody(v);
      expect(b['currency'], 'USD');
      expect(b['validUntil'], '2027-01-01T02:59:59.000Z');
      expect(b['notes'], isNull);
      expect(b['items'], [
        {
          'kind': 'PART',
          'description': 'Filtro',
          'quantity': 2.5,
          'unitPrice': 10.5,
          'discountPct': 0.125,
          'taxRate': 0.1,
          'optional': false,
        },
      ]);
    });

    test('con una línea inválida lanza (hay que validar antes)', () {
      expect(
        () => toUpdateBody(EditorValues(items: [item(unitPrice: '')])),
        throwsStateError,
      );
    });

    test('sin vigencia manda null', () {
      expect(toUpdateBody(EditorValues())['validUntil'], isNull);
    });
  });

  group('desde el servidor', () {
    test('toEditorValues convierte a texto con coma y a porcentaje', () {
      final e = estimateFromJson(
        estimateJson(
          items: [
            estimateItemJson(
              quantity: 1.5,
              unitPrice: 333.33,
              discountPct: 0.075,
              taxRate: 0.1,
              kind: 'PART',
            ),
          ],
          validUntil: '2026-12-31T02:59:59.000Z',
          notes: 'Gracias',
        ),
      );
      final v = toEditorValues(e);
      expect(v.currency, Currency.uyu);
      expect(v.validUntil, '2026-12-30');
      expect(v.notes, 'Gracias');
      final i = v.items.single;
      expect(
        (i.kind, i.quantity, i.unitPrice, i.discount, i.taxRate),
        (ItemKind.part, '1,5', '333,33', '7,5', '0.1'),
      );
    });

    test(
      'ida y vuelta: servidor → editor → cuerpo reproduce los mismos números',
      () {
        final e = estimateFromJson(
          estimateJson(
            items: [
              estimateItemJson(
                quantity: 2,
                unitPrice: 1234.56,
                discountPct: 0.1,
              ),
            ],
          ),
        );
        final body = toUpdateBody(toEditorValues(e));
        final line = (body['items'] as List).single as Map;
        expect(line['quantity'], 2);
        expect(line['unitPrice'], 1234.56);
        expect(line['discountPct'], 0.1);
        expect(line['taxRate'], 0.22);
      },
    );

    test(
      'sameEditorContent ignora espacios y coma/punto; detecta cambios reales',
      () {
        final a = EditorValues(items: [item(unitPrice: '10,5')]);
        final b = EditorValues(
          items: [item(unitPrice: ' 10.5 ', description: ' Cambio de aceite ')],
        );
        expect(sameEditorContent(a, b), isTrue);
        expect(
          sameEditorContent(a, EditorValues(items: [item(unitPrice: '10,6')])),
          isFalse,
        );
        expect(
          sameEditorContent(
            a,
            EditorValues(
              currency: Currency.usd,
              items: [item(unitPrice: '10,5')],
            ),
          ),
          isFalse,
        );
        expect(sameEditorContent(a, EditorValues()), isFalse);
      },
    );
  });
}
