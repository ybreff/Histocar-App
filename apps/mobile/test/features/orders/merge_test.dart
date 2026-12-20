import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/orders/domain/logic/merge.dart';

typedef O = ({String id, int number});

O o(int n, [String? id]) => (id: id ?? 'o$n', number: n);

MergedOrders<O> merge(List<OrderStream<O>> streams) =>
    mergeOrderStreams<O>(streams, idOf: (x) => x.id, numberOf: (x) => x.number);

List<int> numbers(MergedOrders<O> m) => m.items.map((x) => x.number).toList();

void main() {
  test('une flujos completos por número descendente', () {
    final m = merge([
      OrderStream(items: [o(9), o(5), o(1)], hasMore: false),
      OrderStream(items: [o(8), o(7)], hasMore: false),
    ]);
    expect(numbers(m), [9, 8, 7, 5, 1]);
    expect(m.hasMore, isFalse);
  });

  test(
    'oculta lo que está por debajo del corte de un flujo con más páginas',
    () {
      // A tiene más páginas y su último cargado es 50: puede faltar un 49..41 de A.
      // B completo con 40: no puede aparecer antes de esos.
      final m = merge([
        OrderStream(items: [o(60), o(50)], hasMore: true),
        OrderStream(items: [o(55), o(40)], hasMore: false),
      ]);
      expect(numbers(m), [60, 55, 50]);
      expect(m.hasMore, isTrue);
    },
  );

  test(
    'con varios flujos pendientes el corte es el MAYOR de los últimos números',
    () {
      final m = merge([
        OrderStream(items: [o(90), o(70)], hasMore: true),
        OrderStream(items: [o(80), o(60)], hasMore: true),
      ]);
      expect(numbers(m), [90, 80, 70]);
    },
  );

  test(
    'una orden duplicada (cambió de estado entre páginas) sale una sola vez',
    () {
      final m = merge([
        OrderStream(items: [o(5, 'x'), o(3)], hasMore: false),
        OrderStream(items: [o(5, 'x')], hasMore: false),
      ]);
      expect(m.items.map((e) => e.id), ['x', 'o3']);
    },
  );

  test('empate de número: gana el flujo anterior', () {
    final m = merge([
      OrderStream(items: [o(5, 'a')], hasMore: false),
      OrderStream(items: [o(5, 'b')], hasMore: false),
    ]);
    expect(m.items.map((e) => e.id), ['a', 'b']);
  });

  test('sin flujos o vacíos', () {
    expect(merge([]).items, isEmpty);
    expect(
      merge([const OrderStream<O>(items: [], hasMore: true)]).hasMore,
      isTrue,
    );
  });
}
