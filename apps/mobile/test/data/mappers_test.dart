import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/domain/money.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/auth/data/mappers/auth_mappers.dart';
import 'package:gestiontm_mobile/features/auth/domain/entities/auth_entities.dart';
import 'package:gestiontm_mobile/features/customers/data/mappers/customer_mappers.dart';
import 'package:gestiontm_mobile/features/estimates/data/mappers/estimate_mappers.dart';
import 'package:gestiontm_mobile/features/estimates/domain/entities/estimate_entities.dart';
import 'package:gestiontm_mobile/features/evidence/data/mappers/evidence_mappers.dart';
import 'package:gestiontm_mobile/features/evidence/domain/entities/evidence_entities.dart';
import 'package:gestiontm_mobile/features/orders/data/mappers/order_mappers.dart';
import 'package:gestiontm_mobile/features/reception/data/mappers/reception_mappers.dart';
import 'package:gestiontm_mobile/features/vehicles/data/mappers/vehicle_mappers.dart';

import '../support/auth_fixtures.dart';
import '../support/estimate_fakes.dart';
import '../support/order_fixtures.dart';
import '../support/reception_fakes.dart';
import '../support/upload_fakes.dart';

/// La capa `data` traduce JSON de la API a entidades de `domain`. Estos casos fijan las reglas de
/// tolerancia (servidor más nuevo que la app) y de conversión (dinero en centavos).
void main() {
  group('órdenes', () {
    test('resumen: campos y referencias anidadas', () {
      final o = orderSummaryFromJson(
        orderJson(
          number: 7,
          status: 'IN_REPAIR',
          promisedAt: '2026-12-03T12:00:00.000Z',
        ),
      );

      expect(o.number, 7);
      expect(o.status, WorkOrderStatus.inRepair);
      expect(o.vehicle.plate, 'SBD1357');
      expect(o.vehicle.description, 'Toyota Hilux 2018');
      expect(o.customer.phone, '+59899123456');
      expect(o.assignee?.role, MembershipRole.technician);
      expect(o.promisedAt, '2026-12-03T12:00:00.000Z');
      expect(o.version, 3);
    });

    test(
      'un estado desconocido se trata como "recibida" (no rompe la lista)',
      () {
        final o = orderSummaryFromJson(orderJson(status: 'ESTADO_FUTURO'));
        expect(o.status, WorkOrderStatus.received);
      },
    );

    test('sin asignado el campo es null', () {
      final j = orderJson()..['assignee'] = null;
      expect(orderSummaryFromJson(j).assignee, isNull);
    });

    test('detalle: ítems, y descarta transiciones desconocidas', () {
      final j = orderDetailJson()
        ..['allowedTransitions'] = ['WAITING_PARTS', 'ESTADO_FUTURO'];
      final d = workOrderDetailFromJson(j);

      expect(d.items.map((i) => i.id), ['i1', 'i2']);
      expect(d.items.first.kind.wire, 'LABOR');
      expect(d.items.first.quantity, 1.5);
      expect(d.allowedTransitions, [WorkOrderStatus.waitingParts]);
      expect(d.customerComplaint, 'Ruido en el tren delantero');
      expect(d.publicNote, isNull);
    });

    test('un tipo de ítem desconocido cae en "otro"', () {
      final j = orderDetailJson();
      (j['items'] as List)[0]['kind'] = 'NUEVO';
      expect(workOrderDetailFromJson(j).items.first.kind.wire, 'OTHER');
    });

    test('historial: quién cambió y estado desconocido', () {
      final h = statusHistoryEntryFromJson({
        'id': 'h1',
        'fromStatus': null,
        'toStatus': 'ESTADO_FUTURO',
        'note': null,
        'publicNote': 'Listo',
        'changedBy': {'fullName': 'Ana Pérez'},
        'changedAt': '2026-12-01T15:00:00.000Z',
      });

      expect(h.fromStatus, isNull);
      expect(h.toStatus, WorkOrderStatus.received);
      expect(h.changedByName, 'Ana Pérez');
      expect(h.publicNote, 'Listo');
    });

    test('resultado de guardar ítems', () {
      final r = itemsResultFromJson({
        'items': [
          {
            'id': 'i9',
            'kind': 'PART',
            'description': 'Filtro',
            'quantity': 2,
            'done': false,
            'sortOrder': 0,
          },
        ],
        'version': 9,
      });

      expect(r.version, 9);
      expect(r.items.single.description, 'Filtro');
    });
  });

  group('auth', () {
    test('sesión: usuario, taller y rol', () {
      final s = sessionDataFromJson(sessionJson(role: 'ADMIN'));

      expect(s.accessToken, 'access-1');
      expect(s.user.fullName, 'Ana Pérez');
      expect(s.user.isPlatformAdmin, isFalse);
      expect(s.workshop?.name, 'Taller Uno');
      expect(s.role, MembershipRole.admin);
    });

    test('sesión de admin de plataforma: sin taller ni rol', () {
      final j = sessionJson()
        ..['workshop'] = null
        ..['role'] = null;
      final s = sessionDataFromJson(j);

      expect(s.workshop, isNull);
      expect(s.role, isNull);
    });

    test('/auth/me: permisos como conjunto y can()', () {
      final me = meDataFromJson(
        meJson(permissions: ['work_orders.read', 'work_orders.read', 'x.y']),
      );

      expect(me.permissions, {'work_orders.read', 'x.y'});
      expect(me.can('x.y'), isTrue);
      expect(me.can('otra'), isFalse);
    });

    test(
      'usuario creado desde la app: sin email, con usuario y clave temporal',
      () {
        final u = authUserFromJson({
          'id': 'u9',
          'email': null,
          'username': 'juan@taller-a',
          'fullName': 'Juan',
          'isPlatformAdmin': false,
          'mustChangePassword': true,
        });
        expect(u.email, isNull);
        expect(u.username, 'juan@taller-a');
        expect(u.mustChangePassword, isTrue);
        // Cuenta de email (campos nuevos ausentes o nulos).
        final e = authUserFromJson({
          'id': 'u1',
          'email': 'a@b.uy',
          'fullName': 'Ana',
          'isPlatformAdmin': false,
        });
        expect(e.email, 'a@b.uy');
        expect(e.mustChangePassword, isFalse);
      },
    );

    test('/auth/me: módulos del taller', () {
      final me = meDataFromJson(
        meJson(modules: {'INVENTORY': 'FULL', 'AI_CHAT': 'READ_ONLY'}),
      );
      expect(me.moduleEnabled('INVENTORY'), isTrue);
      expect(me.moduleEnabled('AI_CHAT'), isFalse); // solo lectura no crea
      expect(me.moduleEnabled('MAINTENANCE'), isFalse);
      // Sin el campo (servidor anterior) ningún módulo opcional se asume.
      expect(meDataFromJson(meJson()).moduleEnabled('INVENTORY'), isFalse);
    });

    test('taller elegible: un rol desconocido cae en mecánico', () {
      final w = workshopChoiceFromJson({
        'membershipId': 'm1',
        'workshopId': 'w1',
        'workshopName': 'Taller',
        'workshopStatus': 'ACTIVE',
        'role': 'ROL_FUTURO',
      });

      expect(w.role, MembershipRole.technician);
    });
  });

  group('presupuestos', () {
    test('importes de la API pasan a centavos sin error de coma flotante', () {
      final e = estimateFromJson(
        estimateJson(
          total: 1234.56,
          subtotal: 1011.93,
          taxTotal: 222.63,
          items: [estimateItemJson(unitPrice: 0.1, lineTotal: 0.3)],
        ),
      );

      expect(e.total, BigInt.from(123456));
      expect(e.subtotal, BigInt.from(101193));
      expect(e.taxTotal, BigInt.from(22263));
      expect(e.items.single.lineTotal, BigInt.from(30));
      expect(e.currency, Currency.uyu);
    });

    test(
      'estado desconocido cae en "enviado"; canal desconocido en "otro"',
      () {
        expect(
          estimateSummaryFromJson(estimateJson(status: 'NUEVO')).status,
          EstimateStatus.sent,
        );
        final d = estimateDecisionFromJson({
          'decision': 'REJECTED',
          'channel': 'PALOMA',
          'decidedByName': null,
          'reason': 'Caro',
          'acceptedTotal': null,
          'acceptedCurrency': 'UYU',
          'decidedAt': '2026-12-05T15:00:00.000Z',
        });

        expect(d.approved, isFalse);
        expect(d.channel, DecisionChannel.other);
        expect(d.decidedByName, '');
        expect(d.acceptedTotal, BigInt.zero);
      },
    );

    test('resultado de envío: avisa si la orden no cambió de estado', () {
      final r = sendResultFromJson({
        'estimate': estimateJson(status: 'SENT'),
        'orderStatusChange': {'changed': false, 'message': 'Orden cerrada'},
      });

      expect(r.estimate.status, EstimateStatus.sent);
      expect(r.orderStatusChanged, isFalse);
      expect(r.orderNotMovedMessage, 'Orden cerrada');
    });
  });

  group('evidencias', () {
    test('ítem: quién subió, miniatura y banderas derivadas', () {
      final e = evidenceItemFromJson(
        evidenceJson('ev1', mime: 'image/heic', visibility: 'SHARED'),
      );

      expect(e.visibility, EvidenceVisibility.shared);
      expect(e.uploadedByName, 'Ana Pérez');
      expect(e.isHeic, isTrue);
      expect(e.isPdf, isFalse);
    });

    test('ticket de subida: headers como texto y vencimiento', () {
      final t = uploadTicketFromJson({
        'evidenceId': 'ev1',
        'uploadUrl': 'https://storage/x',
        'headers': {'Content-Type': 'image/jpeg', 'x-n': 5},
        'expiresAt': '2026-12-05T15:10:00.000Z',
      });

      expect(t.headers, {'Content-Type': 'image/jpeg', 'x-n': '5'});
      expect(t.isExpired(DateTime.utc(2026, 12, 5, 15, 9, 50)), isTrue);
      expect(t.isExpired(DateTime.utc(2026, 12, 5, 15, 0)), isFalse);
    });
  });

  group('clientes y vehículos', () {
    test('cliente: tipo por defecto PERSON', () {
      final c = customerFromJson({
        'id': 'c1',
        'fullName': 'Juan',
        'phone': null,
      });
      expect(c.kind, 'PERSON');
      expect(c.documentId, isNull);
    });

    test('vehículo: el dueño sale del objeto customer si falta customerId', () {
      final v = vehicleFromJson({
        'id': 'v1',
        'plate': 'SBD1357',
        'customer': {'id': 'c9', 'fullName': 'Juan Gómez'},
      });

      expect(v.customerId, 'c9');
      expect(v.ownerName, 'Juan Gómez');
      expect(v.description, isEmpty);
    });

    test('lectura de kilometraje: etiqueta legible de la fuente', () {
      final r = mileageReadingFromJson({
        'id': 'r1',
        'value': 120000,
        'readAt': '2026-12-01T15:00:00.000Z',
        'source': 'OWNER_PORTAL',
      });

      expect(r.sourceLabel, 'Cliente (enlace)');
    });
  });

  group('recepción', () {
    test('ignora ítems de checklist y daños desconocidos', () {
      final r = receptionFromJson(
        receptionJson(
          checklist: [
            {'key': 'CLAVE_FUTURA', 'state': 'OK', 'note': null},
          ],
          damages: [
            {'zone': 'ZONA_FUTURA', 'type': 'SCRATCH', 'note': null},
          ],
        ),
      );

      expect(r.checklist, isEmpty);
      expect(r.damages, isEmpty);
    });

    test('una recepción inexistente llega con versión 0', () {
      final r = receptionFromJson(receptionJson(exists: false));

      expect(r.exists, isFalse);
      expect(r.version, 0);
      expect(r.mileage, isNull);
    });
  });
}
