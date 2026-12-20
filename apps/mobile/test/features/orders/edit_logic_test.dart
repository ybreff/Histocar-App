import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/network/api_client.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/orders/domain/logic/items_edit.dart';
import 'package:gestiontm_mobile/features/orders/domain/logic/status_change.dart';
import 'package:gestiontm_mobile/features/orders/domain/logic/summary_edit.dart';
import 'package:gestiontm_mobile/features/orders/domain/entities/order_entities.dart';
import 'package:gestiontm_mobile/features/orders/data/repositories/orders_repository_impl.dart';

import '../../support/fake_adapter.dart';
import '../../support/order_fixtures.dart';

import 'package:gestiontm_mobile/domain/item_kind.dart';
import 'package:gestiontm_mobile/features/orders/data/mappers/order_mappers.dart';
import 'package:gestiontm_mobile/features/orders/domain/entities/order_requests.dart';

WorkOrderDetail detail({
  String status = 'IN_REPAIR',
  List<String>? allowed,
  String? promisedAt,
}) => workOrderDetailFromJson({
  ...orderDetailJson(status: status),
  'promisedAt': promisedAt,
  'allowedTransitions': ?allowed,
});

void main() {
  group('resumen: parche con solo lo cambiado', () {
    final original = detail(promisedAt: '2026-12-05T21:00:00.000Z');

    test('sin cambios: parche vacío', () {
      expect(
        buildSummaryPatch(original, SummaryEdits.fromOrder(original)).isEmpty,
        isTrue,
      );
    });

    test('espacios alrededor no cuentan como cambio', () {
      final e = SummaryEdits(
        complaint: '  Ruido en el tren delantero  ',
        diagnosis: 'Rótula gastada\n',
        publicNote: '   ',
        promisedAt: original.promisedAt,
      );
      expect(buildSummaryPatch(original, e).isEmpty, isTrue);
    });

    test('solo envía los campos que cambiaron, recortados', () {
      final e = SummaryEdits(
        complaint: 'Ruido en el tren delantero',
        diagnosis: '  Rótula y bujes  ',
        publicNote: 'Listo mañana',
        promisedAt: original.promisedAt,
      );
      expect(buildSummaryPatch(original, e).fields, {
        'diagnosis': 'Rótula y bujes',
        'publicNote': 'Listo mañana',
      });
    });

    test('vaciar un campo envía null (borra)', () {
      final e = SummaryEdits(
        complaint: '',
        diagnosis: 'Rótula gastada',
        publicNote: '',
        promisedAt: null,
      );
      final f = buildSummaryPatch(original, e).fields;
      expect(f.keys.toSet(), {'customerComplaint', 'promisedAt'});
      expect(f['customerComplaint'], isNull);
      expect(f['promisedAt'], isNull);
    });

    test('misma fecha en otro formato ISO no es un cambio', () {
      final e = SummaryEdits(
        complaint: 'Ruido en el tren delantero',
        diagnosis: 'Rótula gastada',
        publicNote: '',
        promisedAt: '2026-12-05T21:00:00Z',
      );
      expect(buildSummaryPatch(original, e).isEmpty, isTrue);
    });

    test('límites de longitud', () {
      final e = SummaryEdits(
        complaint: 'a' * 4001,
        diagnosis: 'b' * 8001,
        publicNote: 'c' * 2001,
        promisedAt: null,
      );
      expect(validateSummary(e).keys.toSet(), {
        'customerComplaint',
        'diagnosis',
        'publicNote',
      });
      expect(
        validateSummary(
          SummaryEdits(
            complaint: 'a' * 4000,
            diagnosis: 'b' * 8000,
            publicNote: 'c' * 2000,
            promisedAt: null,
          ),
        ),
        isEmpty,
      );
    });
  });

  group('cantidad', () {
    test('acepta coma o punto y hasta 2 decimales', () {
      expect(parseQuantity('1,5'), Decimal.parse('1.5'));
      expect(parseQuantity(' 2.25 '), Decimal.parse('2.25'));
      expect(parseQuantity('3'), Decimal.parse('3'));
      expect(parseQuantity('99999999.99'), Decimal.parse('99999999.99'));
    });

    test('rechaza lo inválido', () {
      for (final bad in [
        '',
        '0',
        '0,00',
        '-1',
        '1,234',
        'abc',
        '1,5,2',
        '99999999.995',
        '100000000',
      ]) {
        expect(parseQuantity(bad), isNull, reason: bad);
      }
    });
  });

  group('ítems', () {
    final original = [
      workOrderItemFromJson({
        'id': 'i1',
        'kind': 'LABOR',
        'description': 'Cambio de rótula',
        'quantity': 1.5,
        'done': true,
        'sortOrder': 0,
      }),
    ];

    test('sin cambios no marca diferencia', () {
      expect(
        itemsChanged(original, [EditableItem.fromItem(original.first)]),
        isFalse,
      );
    });

    test('detecta edición, alta y baja', () {
      final edited = EditableItem.fromItem(original.first)..quantityText = '2';
      expect(itemsChanged(original, [edited]), isTrue);
      expect(itemsChanged(original, []), isTrue);
      expect(
        itemsChanged(original, [
          EditableItem.fromItem(original.first),
          EditableItem(),
        ]),
        isTrue,
      );
    });

    test('1,5 y 1.50 son la misma cantidad', () {
      final e = EditableItem.fromItem(original.first)..quantityText = '1.50';
      expect(itemsChanged(original, [e]), isFalse);
    });

    test('validación por fila y general', () {
      final v = validateItems([
        EditableItem(description: '  ', quantityText: '1'),
        EditableItem(description: 'ok', quantityText: '0'),
        EditableItem(description: 'ok', quantityText: '1'),
      ]);
      expect(v.rows[0]?.description, isNotNull);
      expect(v.rows[1]?.quantity, isNotNull);
      expect(v.rows[2], isNull);
      expect(v.general, isNull);
      expect(itemsAreValid([EditableItem(description: 'x')]), isTrue);
      expect(
        validateItems([
          for (var i = 0; i < 201; i++) EditableItem(description: 'x'),
        ]).general,
        isNotNull,
      );
    });

    test('payload conserva ids, recorta y manda cantidad numérica', () {
      final payload = itemsPayload([
        EditableItem.fromItem(original.first)..description = '  Cambio  ',
        EditableItem(
          kind: ItemKind.part,
          description: 'Rótula',
          quantityText: '2,5',
        ),
      ]);
      expect(payload[0], {
        'id': 'i1',
        'kind': 'LABOR',
        'description': 'Cambio',
        'quantity': 1.5,
        'done': true,
      });
      expect(payload[1], {
        'kind': 'PART',
        'description': 'Rótula',
        'quantity': 2.5,
        'done': false,
      });
    });
  });

  group('transiciones', () {
    test(
      'principal = siguiente sugerido si la API lo permite; cancelar al final',
      () {
        final r = splitTransitions(
          detail(
            status: 'DIAGNOSING',
            allowed: ['AWAITING_APPROVAL', 'IN_REPAIR', 'CANCELLED'],
          ),
        );
        expect(r.primary, WorkOrderStatus.inRepair);
        expect(r.others, [
          WorkOrderStatus.awaitingApproval,
          WorkOrderStatus.cancelled,
        ]);
      },
    );

    test(
      'si el sugerido no está permitido, el primero que no sea cancelar',
      () {
        final r = splitTransitions(
          detail(status: 'RECEIVED', allowed: ['CANCELLED', 'WAITING_PARTS']),
        );
        expect(r.primary, WorkOrderStatus.waitingParts);
        expect(r.others, [WorkOrderStatus.cancelled]);
      },
    );

    test('orden cerrada: sin acciones', () {
      final r = splitTransitions(detail(status: 'DELIVERED', allowed: []));
      expect(r.primary, isNull);
      expect(r.others, isEmpty);
    });
  });

  group('clasificación de errores de estado', () {
    StatusFailure f(int status, String? code, {bool override = false}) =>
        classifyStatusError(
          ApiException(status: status, code: code),
          canOverrideApproval: override,
        ).failure;

    test('mapea cada caso', () {
      expect(f(412, 'PRECONDITION_FAILED'), StatusFailure.stale);
      expect(f(422, 'INVALID_TRANSITION'), StatusFailure.invalidTransition);
      expect(f(422, 'APPROVAL_REQUIRED'), StatusFailure.approvalRequired);
      expect(
        f(403, 'APPROVAL_OVERRIDE_FORBIDDEN'),
        StatusFailure.overrideForbidden,
      );
      expect(f(409, 'WORK_ORDER_CLOSED'), StatusFailure.closed);
      expect(f(404, 'WORK_ORDER_NOT_FOUND'), StatusFailure.notFound);
      expect(f(500, null), StatusFailure.other);
      expect(
        classifyStatusError(
          const ApiException.network(),
          canOverrideApproval: false,
        ).failure,
        StatusFailure.network,
      );
    });

    test('recargar solo cuando corresponde', () {
      bool reload(int s, String c) => classifyStatusError(
        ApiException(status: s, code: c),
        canOverrideApproval: false,
      ).needsReload;
      expect(reload(412, 'PRECONDITION_FAILED'), isTrue);
      expect(reload(422, 'INVALID_TRANSITION'), isTrue);
      expect(reload(409, 'WORK_ORDER_CLOSED'), isTrue);
      expect(reload(422, 'APPROVAL_REQUIRED'), isFalse);
    });

    test('el mensaje de aprobación depende de si el rol puede registrarla', () {
      String msg(bool o) => classifyStatusError(
        const ApiException(status: 422, code: 'APPROVAL_REQUIRED'),
        canOverrideApproval: o,
      ).message;
      expect(msg(true), contains('aprobación presencial'));
      expect(msg(false), contains('recepción'));
      expect(msg(false), isNot(contains('presencial')));
    });
  });

  group('repositorio: escrituras', () {
    late FakeAdapter adapter;
    late DioOrdersRepository repo;

    setUp(() {
      adapter = FakeAdapter((_) => FakeResponse(200, orderDetailJson()));
      final dio = Dio(BaseOptions(baseUrl: 'http://x/api/v1'))
        ..httpClientAdapter = adapter
        ..interceptors.add(ProblemDetailsInterceptor());
      repo = DioOrdersRepository(dio);
    });

    test(
      'changeStatus: POST con If-Match y notas recortadas (vacías se omiten)',
      () async {
        await repo.changeStatus(
          'o1',
          to: WorkOrderStatus.inRepair,
          version: 7,
          note: '  revisado  ',
          publicNote: '   ',
          approvalOverride: true,
        );
        final r = adapter.requests.single;
        expect(r.method, 'POST');
        expect(r.path, '/work-orders/o1/status');
        expect(r.headers['If-Match'], '7');
        expect(r.data, {
          'toStatus': 'IN_REPAIR',
          'note': 'revisado',
          'approvalOverride': true,
        });
      },
    );

    test('changeStatus sin override no envía la clave', () async {
      await repo.changeStatus('o1', to: WorkOrderStatus.diagnosing, version: 1);
      expect(adapter.requests.single.data, {'toStatus': 'DIAGNOSING'});
    });

    test('update: PATCH con If-Match y null explícito para borrar', () async {
      await repo.update(
        'o1',
        version: 3,
        patch: const OrderPatch({'diagnosis': null, 'publicNote': 'x'}),
      );
      final r = adapter.requests.single;
      expect(r.method, 'PATCH');
      expect(r.headers['If-Match'], '3');
      expect(r.data, {'diagnosis': null, 'publicNote': 'x'});
    });

    test('setItems: PUT y parseo de ítems + versión', () async {
      adapter.handler = (_) => const FakeResponse(200, {
        'items': [
          {
            'id': 'i9',
            'kind': 'PART',
            'description': 'Filtro',
            'quantity': 1,
            'done': false,
            'sortOrder': 0,
          },
        ],
        'version': 8,
      });
      final res = await repo.setItems(
        'o1',
        version: 7,
        items: [
          {
            'kind': 'PART',
            'description': 'Filtro',
            'quantity': 1,
            'done': false,
          },
        ],
      );
      final r = adapter.requests.single;
      expect(r.method, 'PUT');
      expect(r.path, '/work-orders/o1/items');
      expect(r.headers['If-Match'], '7');
      expect(res.version, 8);
      expect(res.items.single.description, 'Filtro');
    });

    test('412 y 422 llegan como ApiException con sus extensiones', () async {
      adapter.handler = (_) => const FakeResponse(412, {
        'code': 'PRECONDITION_FAILED',
        'currentVersion': 9,
      });
      await expectLater(
        repo.update(
          'o1',
          version: 1,
          patch: const OrderPatch({'diagnosis': 'x'}),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.isPreconditionFailed, '412', isTrue)
              .having(
                (e) => e.extensions['currentVersion'],
                'currentVersion',
                9,
              ),
        ),
      );
      adapter.handler = (_) => const FakeResponse(422, {
        'code': 'INVALID_TRANSITION',
        'allowed': ['AWAITING_APPROVAL'],
      });
      await expectLater(
        repo.changeStatus('o1', to: WorkOrderStatus.delivered, version: 1),
        throwsA(
          isA<ApiException>().having(
            (e) => e.extensions['allowed'],
            'allowed',
            ['AWAITING_APPROVAL'],
          ),
        ),
      );
    });
  });
}
