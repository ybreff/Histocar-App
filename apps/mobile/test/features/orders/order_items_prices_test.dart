import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/item_kind.dart';
import 'package:gestiontm_mobile/domain/money.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/features/orders/data/mappers/order_mappers.dart';
import 'package:gestiontm_mobile/features/orders/domain/logic/items_edit.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_fixtures.dart';
import '../../support/order_fixtures.dart';
import '../../support/parts_fakes.dart';
import '../../support/pump_app.dart';

const frontDeskPermissions = [
  ...technicianPermissions,
  'work_orders.prices',
  'inventory.read',
];
const inventoryOn = {'INVENTORY': 'FULL'};

Map<String, dynamic> itemJson(
  String id, {
  String kind = 'LABOR',
  String description = 'Cambio de rótula',
  num quantity = 1,
  bool done = false,
  int sortOrder = 0,
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'kind': kind,
  'description': description,
  'quantity': quantity,
  'done': done,
  'sortOrder': sortOrder,
  ...extra,
};

/// Abre el detalle de una orden con ítems y permisos a elección, y va a la pestaña Ítems.
Future<({TestApp app, FakeOrdersRepository repo})> openItems(
  WidgetTester tester, {
  required List<Map<String, dynamic>> items,
  String status = 'DIAGNOSING',
  List<String> permissions = technicianPermissions,
  Map<String, String>? modules,
  Map<String, Object?> detailExtra = const {},
  FakePartsRepository? parts,
}) async {
  final repo = FakeOrdersRepository(
    [order(2, status: WorkOrderStatus.tryParse(status)!)],
    detail: {
      ...orderDetailJson(number: 2, status: status),
      'allowedTransitions': ['IN_REPAIR', 'CANCELLED'],
      'items': items,
      ...detailExtra,
    },
  );
  final app = TestApp(
    api: FakeAuthRepository()..onRefresh = (_) async => grant(),
    store: InMemoryRefreshTokenStore('rt'),
    repo: repo,
    permissions: permissions,
    role: 'RECEPTIONIST',
    modules: modules,
    parts: parts,
  );
  await app.pump(tester);
  await tester.tap(find.text('OT-000002'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Ítems'));
  await tester.pumpAndSettle();
  return (app: app, repo: repo);
}

Future<void> save(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('Guardar trabajos'),
    200,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.tap(find.text('Guardar trabajos'));
  await tester.pumpAndSettle();
}

void main() {
  group('lógica de ítems con precio', () {
    test('mapper: precio, descuento, IVA, repuesto, bloqueo y totales', () {
      final detail = workOrderDetailFromJson({
        ...orderDetailJson(),
        'warrantyId': 'w1',
        'currency': 'USD',
        'pricing': {
          'currency': 'USD',
          'subtotal': 100.5,
          'taxTotal': 22.11,
          'total': 122.61,
          'pricedItems': 1,
          'unpricedItems': 2,
        },
        'items': [
          itemJson(
            'i1',
            kind: 'PART',
            extra: {
              'partId': 'p1',
              'fromEstimate': true,
              'stockIssued': true,
              'unitPrice': 100.5,
              'discountPct': 0.1,
              'taxRate': 0.22,
              'lineTotal': 122.61,
            },
          ),
        ],
      });
      expect(detail.isWarrantyClaim, isTrue);
      expect(detail.currency, Currency.usd);
      expect(detail.pricing!.total, 122.61);
      expect(detail.pricing!.unpricedItems, 2);
      final item = detail.items.single;
      expect(item.partId, 'p1');
      expect(item.fromEstimate, isTrue);
      expect(item.stockIssued, isTrue);
      expect(item.unitPrice, 100.5);
      expect(item.discountPct, 0.1);
      expect(item.lineTotal, 122.61);
    });

    test('mapper: sin permiso de precios no hay moneda ni totales', () {
      final detail = workOrderDetailFromJson(orderDetailJson());
      expect(detail.currency, isNull);
      expect(detail.pricing, isNull);
      expect(detail.isWarrantyClaim, isFalse);
      expect(detail.items.first.unitPrice, isNull);
      expect(detail.items.first.partId, isNull);
    });

    test('payload sin permiso de precios: no viaja ningún importe', () {
      final rows = [EditableItem(description: 'A', unitPriceText: '10')];
      final body = itemsPayload(rows).single;
      expect(body.containsKey('unitPrice'), isFalse);
      expect(body.containsKey('currency'), isFalse);
    });

    test('payload con precios: precio, descuento en fracción e IVA', () {
      final rows = [
        EditableItem(
          description: 'Aceite',
          quantityText: '2',
          unitPriceText: '450,50',
          discountText: '10',
          taxRateText: '0.1',
        ),
        EditableItem(description: 'Sin precio'),
      ];
      final body = itemsPayload(rows, withPrices: true);
      expect(body[0]['unitPrice'], 450.5);
      expect(body[0]['discountPct'], 0.1);
      expect(body[0]['taxRate'], 0.1);
      // Sin precio viaja null (lo quita) y sin descuento ni IVA.
      expect(body[1]['unitPrice'], isNull);
      expect(body[1].containsKey('discountPct'), isFalse);
      expect(body[1].containsKey('taxRate'), isFalse);
    });

    test('partId: solo en repuestos, y null solo si el ítem ya lo tenía', () {
      final original = [
        workOrderItemFromJson(
          itemJson('i1', kind: 'PART', extra: {'partId': 'p1'}),
        ),
        workOrderItemFromJson(itemJson('i2', kind: 'PART')),
      ];
      final rows = [
        EditableItem(id: 'i1', kind: ItemKind.part, description: 'a'),
        EditableItem(id: 'i2', kind: ItemKind.part, description: 'b'),
        EditableItem(kind: ItemKind.part, description: 'c', partId: 'p9'),
        EditableItem(kind: ItemKind.labor, description: 'd', partId: 'p9'),
      ];
      final body = itemsPayload(rows, original: original, canPickParts: true);
      expect(body[0].containsKey('partId'), isTrue); // lo tenía: null lo quita
      expect(body[0]['partId'], isNull);
      expect(
        body[1].containsKey('partId'),
        isFalse,
      ); // no lo tenía: se conserva
      expect(body[2]['partId'], 'p9');
      expect(body[3].containsKey('partId'), isFalse); // no es repuesto
      // Sin el módulo nunca viaja.
      expect(
        itemsPayload(
          rows,
          original: original,
        ).any((m) => m.containsKey('partId')),
        isFalse,
      );
    });

    test('totales en vivo: solo suman las filas con precio', () {
      final rows = [
        EditableItem(
          description: 'a',
          quantityText: '2',
          unitPriceText: '100',
          taxRateText: '0.22',
        ),
        EditableItem(
          description: 'b',
          unitPriceText: '50',
          discountText: '10',
          taxRateText: '0',
        ),
        EditableItem(description: 'sin precio'),
      ];
      final totals = itemsLiveTotals(rows)!;
      expect(moneyString(totals.subtotal), '245.00'); // 200 + 45
      expect(moneyString(totals.taxTotal), '44.00');
      expect(moneyString(totals.total), '289.00');
      expect(unpricedCount(rows), 1);
      expect(moneyString(itemLineTotal(rows[0])!), '244.00');
      expect(itemLineTotal(rows[2]), isNull);
    });

    test('validación de precio y descuento solo con permiso', () {
      final rows = [
        EditableItem(
          description: 'a',
          unitPriceText: '1,234',
          discountText: '101',
        ),
      ];
      expect(itemsAreValid(rows), isTrue);
      final v = validateItems(rows, withPrices: true);
      expect(v.rows.single!.unitPrice, isNotNull);
      expect(v.rows.single!.discount, isNotNull);
      // Sin precio no se valida el descuento (no viaja).
      expect(
        itemsAreValid([
          EditableItem(description: 'a', discountText: 'x'),
        ], withPrices: true),
        isTrue,
      );
    });

    test('lo que viene del presupuesto no se valida (la API lo conserva)', () {
      final rows = [
        EditableItem(description: '', quantityText: '0', fromEstimate: true),
      ];
      expect(itemsAreValid(rows, withPrices: true), isTrue);
    });

    test('itemsChanged detecta precio, descuento, IVA y repuesto', () {
      final original = [
        workOrderItemFromJson(
          itemJson(
            'i1',
            quantity: 2,
            extra: {'unitPrice': 100, 'discountPct': 0.1, 'taxRate': 0.1},
          ),
        ),
      ];
      EditableItem same() => EditableItem.fromItem(original.single);
      expect(itemsChanged(original, [same()], withPrices: true), isFalse);
      expect(
        itemsChanged(original, [
          same()..unitPriceText = '101',
        ], withPrices: true),
        isTrue,
      );
      expect(
        itemsChanged(original, [same()..discountText = '5'], withPrices: true),
        isTrue,
      );
      expect(
        itemsChanged(original, [
          same()..taxRateText = '0.22',
        ], withPrices: true),
        isTrue,
      );
      expect(
        itemsChanged(original, [same()..unitPriceText = ''], withPrices: true),
        isTrue,
      );
      // Sin el permiso los importes no cuentan.
      expect(itemsChanged(original, [same()..unitPriceText = '101']), isFalse);
      expect(itemsChanged(original, [same()..partId = 'p1']), isTrue);
    });

    test('estados que descuentan stock', () {
      for (final s in [
        WorkOrderStatus.inRepair,
        WorkOrderStatus.waitingParts,
        WorkOrderStatus.readyForPickup,
        WorkOrderStatus.delivered,
      ]) {
        expect(s.consumesStock, isTrue, reason: s.wire);
      }
      for (final s in [
        WorkOrderStatus.received,
        WorkOrderStatus.diagnosing,
        WorkOrderStatus.awaitingApproval,
        WorkOrderStatus.cancelled,
      ]) {
        expect(s.consumesStock, isFalse, reason: s.wire);
      }
    });
  });

  group('pestaña Ítems', () {
    testWidgets('mecánico: sin precios, moneda ni totales', (tester) async {
      await openItems(
        tester,
        items: [
          itemJson('i1', extra: {'unitPrice': 10}),
        ],
      );
      expect(find.text('Precio sin IVA'), findsNothing);
      expect(find.text('Moneda'), findsNothing);
      expect(find.text('Total'), findsNothing);
      expect(find.text('Agregar repuesto del inventario'), findsNothing);
    });

    testWidgets(
      'recepción: campos de precio, total de línea y totales en vivo',
      (tester) async {
        await openItems(
          tester,
          permissions: frontDeskPermissions,
          items: [itemJson('i1', quantity: 2)],
          detailExtra: {'currency': 'UYU', 'pricing': null},
        );
        expect(find.text('Moneda'), findsOneWidget);
        expect(find.text('Precio sin IVA'), findsOneWidget);
        expect(find.text('Descuento (%)'), findsOneWidget);
        expect(find.text('IVA'), findsWidgets);
        expect(find.text('Ítems sin precio, que no suman: 1.'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Precio sin IVA'),
          '100',
        );
        await tester.pump();
        // 2 x 100 + 22 % = 244,00
        expect(find.text(r'$ 244,00'), findsNWidgets(2)); // línea y total
        expect(find.text(r'$ 200,00'), findsOneWidget); // subtotal
        expect(find.text(r'$ 44,00'), findsOneWidget); // IVA
        expect(find.text('Ítems sin precio, que no suman: 1.'), findsNothing);
      },
    );

    testWidgets('guardar con precios envía importes y moneda', (tester) async {
      final t = await openItems(
        tester,
        permissions: frontDeskPermissions,
        items: [itemJson('i1')],
        detailExtra: {'currency': 'UYU', 'pricing': null},
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Precio sin IVA'),
        '1500,50',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Descuento (%)'),
        '10',
      );
      await tester.pump();
      await save(tester);

      final w = t.repo.writes.single;
      expect(w['currency'], 'UYU');
      final item = (w['items'] as List).single as Map<String, Object?>;
      expect(item['unitPrice'], 1500.5);
      expect(item['discountPct'], 0.1);
      expect(item['taxRate'], 0.22);
      expect(find.text('Trabajos guardados.'), findsOneWidget);
    });

    testWidgets('precio inválido: muestra el error y no envía', (tester) async {
      final t = await openItems(
        tester,
        permissions: frontDeskPermissions,
        items: [itemJson('i1')],
        detailExtra: {'currency': 'UYU', 'pricing': null},
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Precio sin IVA'),
        '12,345',
      );
      await tester.pump();
      await save(tester);
      expect(t.repo.writes, isEmpty);
      expect(find.text('Precio inválido (hasta 2 decimales).'), findsOneWidget);
    });

    testWidgets('con ítems con precio la moneda queda fija', (tester) async {
      await openItems(
        tester,
        permissions: frontDeskPermissions,
        items: [
          itemJson(
            'i1',
            extra: {'unitPrice': 100, 'discountPct': 0, 'taxRate': 0.22},
          ),
        ],
        detailExtra: {
          'currency': 'USD',
          'pricing': {
            'currency': 'USD',
            'subtotal': 100,
            'taxTotal': 22,
            'total': 122,
            'pricedItems': 1,
            'unpricedItems': 0,
          },
        },
      );
      expect(find.text('Moneda: Dólares (USD)'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<Currency>), findsNothing);
      expect(find.text('US\$ 122,00'), findsWidgets);
    });

    testWidgets('ítem del presupuesto aprobado: solo se marca como hecho', (
      tester,
    ) async {
      final t = await openItems(
        tester,
        permissions: frontDeskPermissions,
        items: [
          itemJson(
            'i1',
            description: 'Pastillas',
            extra: {
              'fromEstimate': true,
              'unitPrice': 100,
              'discountPct': 0,
              'taxRate': 0.22,
            },
          ),
          itemJson('i2', description: 'Mano de obra extra', sortOrder: 1),
        ],
        detailExtra: {
          'currency': 'UYU',
          'pricing': {
            'currency': 'UYU',
            'subtotal': 100,
            'taxTotal': 22,
            'total': 122,
            'pricedItems': 1,
            'unpricedItems': 1,
          },
        },
      );
      expect(find.text('Pastillas'), findsOneWidget);
      expect(
        find.text('Del presupuesto aprobado · solo se marca como hecho'),
        findsOneWidget,
      );
      // Solo el ítem libre tiene campos de descripción.
      expect(find.widgetWithText(TextField, 'Descripción'), findsOneWidget);
      expect(find.byTooltip('Quitar trabajo'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Hecho').first);
      await tester.pump();
      await save(tester);
      final items = t.repo.writes.single['items'] as List;
      expect((items[0] as Map)['id'], 'i1');
      expect((items[0] as Map)['done'], isTrue);
    });

    testWidgets('ORDER_ITEM_LOCKED: mensaje claro con "Recargar"', (
      tester,
    ) async {
      final t = await openItems(tester, items: [itemJson('i1')]);
      await tester.tap(find.widgetWithText(FilterChip, 'Hecho'));
      await tester.pump();
      t.repo.nextWriteError = const ApiException(
        status: 422,
        code: 'ORDER_ITEM_LOCKED',
      );
      await save(tester);
      expect(
        find.textContaining('viene de un presupuesto aprobado'),
        findsOneWidget,
      );
      expect(find.text('Recargar'), findsOneWidget);
    });

    testWidgets('solo lectura: precios por línea y totales con el permiso', (
      tester,
    ) async {
      await openItems(
        tester,
        status: 'DELIVERED',
        permissions: frontDeskPermissions,
        items: [
          itemJson(
            'i1',
            quantity: 2,
            extra: {
              'unitPrice': 100,
              'discountPct': 0,
              'taxRate': 0.22,
              'lineTotal': 244,
            },
          ),
        ],
        detailExtra: {
          'currency': 'UYU',
          'pricing': {
            'currency': 'UYU',
            'subtotal': 200,
            'taxTotal': 44,
            'total': 244,
            'pricedItems': 1,
            'unpricedItems': 0,
          },
        },
      );
      expect(find.text(r'$ 244,00'), findsNWidgets(2)); // línea y total
      expect(find.text('Subtotal'), findsOneWidget);
    });

    testWidgets('solo lectura sin permiso de precios: no muestra importes', (
      tester,
    ) async {
      await openItems(tester, status: 'DELIVERED', items: [itemJson('i1')]);
      expect(find.text('Subtotal'), findsNothing);
    });
  });

  group('orden por garantía', () {
    testWidgets('no ofrece la pestaña Presupuesto y explica el flujo', (
      tester,
    ) async {
      await openItems(
        tester,
        permissions: [...frontDeskPermissions, 'estimates.read'],
        items: [itemJson('i1')],
        detailExtra: {'warrantyId': 'g1', 'currency': 'UYU'},
      );
      expect(find.widgetWithText(Tab, 'Presupuesto'), findsNothing);
      expect(
        find.textContaining('Orden por garantía: no lleva presupuesto'),
        findsOneWidget,
      );
    });

    testWidgets('una orden común sí lleva Presupuesto y no el aviso', (
      tester,
    ) async {
      await openItems(
        tester,
        permissions: [...frontDeskPermissions, 'estimates.read'],
        items: [itemJson('i1')],
        detailExtra: {'currency': 'UYU'},
      );
      expect(find.widgetWithText(Tab, 'Presupuesto'), findsOneWidget);
      expect(find.textContaining('Orden por garantía'), findsNothing);
    });

    testWidgets('el aviso desaparece con la orden cerrada', (tester) async {
      await openItems(
        tester,
        status: 'DELIVERED',
        items: [itemJson('i1')],
        detailExtra: {'warrantyId': 'g1'},
      );
      expect(find.textContaining('Orden por garantía'), findsNothing);
    });
  });

  group('repuestos del inventario', () {
    testWidgets('sin el módulo habilitado no hay selector', (tester) async {
      await openItems(
        tester,
        permissions: frontDeskPermissions,
        modules: const {'INVENTORY': 'NONE'},
        items: [itemJson('i1')],
        detailExtra: {'currency': 'UYU'},
      );
      expect(find.text('Agregar repuesto del inventario'), findsNothing);
    });

    testWidgets(
      'elegir un repuesto precarga nombre, precio e IVA y envía partId',
      (tester) async {
        final t = await openItems(
          tester,
          permissions: frontDeskPermissions,
          modules: inventoryOn,
          items: [],
          detailExtra: {'currency': 'UYU'},
        );
        await tester.tap(find.text('Agregar repuesto del inventario'));
        await tester.pump();
        await tester.tap(find.text('Elegir repuesto del inventario'));
        await tester.pumpAndSettle();
        expect(find.text('Aceite 5W30'), findsOneWidget);
        expect(find.text('En stock: 10 lt'), findsOneWidget);
        await tester.tap(find.text('Aceite 5W30'));
        await tester.pumpAndSettle();

        // Nombre y precio por unidad precargados; unidad en la cantidad.
        expect(
          tester
              .widget<TextField>(find.widgetWithText(TextField, 'Descripción'))
              .controller!
              .text,
          'Aceite 5W30',
        );
        expect(
          tester
              .widget<TextField>(
                find.widgetWithText(TextField, 'Precio sin IVA'),
              )
              .controller!
              .text,
          '450,5',
        );
        expect(
          find.textContaining('Repuesto ACE-5W30 · En stock: 10 lt'),
          findsOneWidget,
        );
        expect(find.text('Se descuenta al pasar a reparación'), findsOneWidget);

        await save(tester);
        final item = (t.repo.writes.single['items'] as List).single as Map;
        expect(item['kind'], 'PART');
        expect(item['partId'], 'p1');
        expect(item['unitPrice'], 450.5);
      },
    );

    testWidgets('avisa cuánto falta si la cantidad supera la existencia', (
      tester,
    ) async {
      await openItems(
        tester,
        permissions: frontDeskPermissions,
        modules: inventoryOn,
        parts: FakePartsRepository([testPart(onHand: 3)]),
        items: [
          itemJson('i1', kind: 'PART', quantity: 5, extra: {'partId': 'p1'}),
        ],
        detailExtra: {'currency': 'UYU'},
      );
      expect(find.text('Faltan 2 lt'), findsOneWidget);
    });

    testWidgets('con la orden en reparación: estado del descuento y aviso', (
      tester,
    ) async {
      await openItems(
        tester,
        status: 'IN_REPAIR',
        permissions: frontDeskPermissions,
        modules: inventoryOn,
        items: [
          itemJson(
            'i1',
            kind: 'PART',
            extra: {'partId': 'p1', 'stockIssued': true},
          ),
          itemJson(
            'i2',
            kind: 'PART',
            description: 'Filtro',
            sortOrder: 1,
            extra: {'partId': 'p1', 'stockIssued': false},
          ),
        ],
        detailExtra: {'currency': 'UYU'},
      );
      expect(find.text('Descontado del stock'), findsOneWidget);
      expect(find.text('Sin descontar del stock'), findsOneWidget);
      expect(
        find.textContaining('no se descontaron del stock'),
        findsOneWidget,
      );
    });

    testWidgets(
      'quitar el repuesto de un ítem que lo tenía envía partId null',
      (tester) async {
        final t = await openItems(
          tester,
          permissions: frontDeskPermissions,
          modules: inventoryOn,
          items: [
            itemJson('i1', kind: 'PART', extra: {'partId': 'p1'}),
          ],
          detailExtra: {'currency': 'UYU'},
        );
        await tester.tap(find.text('Quitar repuesto'));
        await tester.pump();
        await save(tester);
        final item = (t.repo.writes.single['items'] as List).single as Map;
        expect(item.containsKey('partId'), isTrue);
        expect(item['partId'], isNull);
      },
    );

    testWidgets('INSUFFICIENT_STOCK: muestra su motivo', (tester) async {
      final t = await openItems(
        tester,
        permissions: frontDeskPermissions,
        modules: inventoryOn,
        items: [
          itemJson('i1', kind: 'PART', extra: {'partId': 'p1'}),
        ],
        detailExtra: {'currency': 'UYU'},
      );
      await tester.tap(find.widgetWithText(FilterChip, 'Hecho'));
      await tester.pump();
      t.repo.nextWriteError = const ApiException(
        status: 409,
        code: 'INSUFFICIENT_STOCK',
      );
      await save(tester);
      expect(find.textContaining('No hay stock suficiente'), findsOneWidget);
    });
  });
}
