import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/features/orders/domain/logic/new_order_form.dart';
import 'package:gestiontm_mobile/features/orders/domain/usecases/new_order_submitter.dart';
import 'package:gestiontm_mobile/features/vehicles/domain/entities/vehicle_entities.dart';

import '../../support/customer_vehicle_fakes.dart';
import '../../support/order_fixtures.dart';

import 'package:gestiontm_mobile/core/utils/idempotency_keys.dart';

void main() {
  final now = DateTime(2026, 12, 5);

  Map<String, String> validate(
    NewOrderValues v, {
    bool hasVehicle = false,
    CustomerMode mode = CustomerMode.newCustomer,
    PickedCustomer? picked,
  }) => validateNewOrder(
    v,
    hasVehicle: hasVehicle,
    mode: mode,
    picked: picked,
    now: now,
  );

  group('validación', () {
    const okNew = NewOrderValues(
      plate: 'sbd 1357',
      customerFullName: 'Juan Gómez',
      customerPhone: '099 123 456',
    );

    test(
      'vehículo nuevo + cliente nuevo válidos',
      () => expect(validate(okNew), isEmpty),
    );

    test('la matrícula es obligatoria y se valida normalizada', () {
      expect(validate(okNew.copyWith(plate: '')).keys, contains('plate'));
      expect(validate(okNew.copyWith(plate: 'AB')).keys, contains('plate'));
      expect(validate(okNew.copyWith(plate: 'abc-123')), isEmpty);
      expect(validate(okNew.copyWith(plate: 'ñandú')).keys, contains('plate'));
    });

    test(
      'con vehículo encontrado no se piden cliente ni datos del vehículo',
      () {
        expect(
          validate(const NewOrderValues(plate: 'SBD1357'), hasVehicle: true),
          isEmpty,
        );
      },
    );

    test('cliente existente: hay que elegir uno', () {
      const v = NewOrderValues(plate: 'SBD1357');
      expect(validate(v, mode: CustomerMode.existing).keys, ['customer']);
      expect(
        validate(
          v,
          mode: CustomerMode.existing,
          picked: const PickedCustomer(id: 'c', fullName: 'X', phone: null),
        ),
        isEmpty,
      );
    });

    test('cliente nuevo: nombre ≤ 200 y teléfono válido', () {
      expect(validate(okNew.copyWith(customerFullName: '  ')).keys, [
        'customerFullName',
      ]);
      expect(validate(okNew.copyWith(customerFullName: 'a' * 201)).keys, [
        'customerFullName',
      ]);
      expect(validate(okNew.copyWith(customerPhone: '')).keys, [
        'customerPhone',
      ]);
      expect(validate(okNew.copyWith(customerPhone: '12345')).keys, [
        'customerPhone',
      ]);
      expect(
        validate(okNew.copyWith(customerPhone: '+54 11 1234 5678')),
        isEmpty,
      );
    });

    test('año entre 1900 y el año próximo', () {
      expect(validate(okNew.copyWith(year: '1899')).keys, ['year']);
      expect(validate(okNew.copyWith(year: '2028')).keys, ['year']);
      expect(validate(okNew.copyWith(year: '2027')), isEmpty);
      expect(validate(okNew.copyWith(year: '20x1')).keys, ['year']);
      expect(validate(okNew.copyWith(year: '')), isEmpty);
    });

    test('kilometraje, motivo y textos largos', () {
      expect(validate(okNew.copyWith(mileage: '10000000')).keys, ['mileage']);
      expect(validate(okNew.copyWith(mileage: '12a')).keys, ['mileage']);
      expect(validate(okNew.copyWith(mileage: '9999999')), isEmpty);
      expect(validate(okNew.copyWith(complaint: 'a' * 4001)).keys, [
        'complaint',
      ]);
      expect(
        validate(okNew.copyWith(brand: 'a' * 81, model: 'b' * 81)).keys.toSet(),
        {'brand', 'model'},
      );
    });
  });

  group('atajos de motivos', () {
    test(
      'agrega separando por coma, sin duplicar (sin distinguir mayúsculas)',
      () {
        expect(appendChip('', 'Ruido'), 'Ruido');
        expect(appendChip('Ruido', 'Frenos'), 'Ruido, Frenos');
        expect(appendChip('Ruido, Frenos', 'ruido'), 'Ruido, Frenos');
        expect(appendChip('Ruido,  ', 'Luces'), 'Ruido, Luces');
        expect(appendChip('algo\nFrenos', 'FRENOS'), 'algo\nFrenos');
      },
    );

    test('son los 8 del panel web', () => expect(complaintChips, hasLength(8)));
  });

  group('Idempotency-Key', () {
    test('misma clave para el mismo cuerpo; nueva si el cuerpo cambia; nueva tras renovar', () {
      final keys = IdempotencyKeys(Random(1));
      final a = keys.keyFor({'x': 1});
      expect(keys.keyFor({'x': 1}), a);
      final b = keys.keyFor({'x': 2});
      expect(b, isNot(a));
      keys.renew();
      expect(keys.keyFor({'x': 2}), isNot(b));
    });

    test('claves de 32 hex', () {
      expect(IdempotencyKeys().keyFor('a'), matches(RegExp(r'^[0-9a-f]{32}$')));
    });
  });

  group('secuencia de creación', () {
    late FakeCustomersRepository customers;
    late FakeVehiclesRepository vehicles;
    late FakeOrdersRepository orders;
    late NewOrderSubmitter submitter;

    setUp(() {
      customers = FakeCustomersRepository();
      vehicles = FakeVehiclesRepository();
      orders = FakeOrdersRepository([]);
      submitter = NewOrderSubmitter(
        customers: customers,
        vehicles: vehicles,
        orders: orders,
      );
    });

    const existingVehicle = Vehicle(
      id: 'veh-9',
      customerId: 'cust-9',
      ownerName: 'Ana Pérez',
      plate: 'SBD1357',
      brand: 'Toyota',
      model: 'Hilux',
      year: 2018,
    );

    Future<SubmitResult?> submit(
      NewOrderValues v, {
      Vehicle? vehicle,
      CustomerMode mode = CustomerMode.newCustomer,
      PickedCustomer? picked,
      bool canAssign = false,
    }) => submitter.submit(
      v,
      vehicle: vehicle,
      mode: mode,
      picked: picked,
      canAssign: canAssign,
    );

    test(
      'vehículo existente: solo crea la orden, a nombre del dueño del vehículo',
      () async {
        final r = await submit(
          const NewOrderValues(
            plate: 'SBD1357',
            complaint: '  Ruido  ',
            mileage: '120000',
            promisedAt: '2026-12-06T21:00:00.000Z',
          ),
          vehicle: existingVehicle,
        );
        r as SubmitSuccess;
        expect(customers.creates, isEmpty);
        expect(vehicles.creates, isEmpty);
        final c = orders.created.single;
        expect(c['vehicleId'], 'veh-9');
        expect(c['customerId'], 'cust-9');
        expect(c['complaint'], '  Ruido  '); // el repositorio recorta
        expect(c['mileage'], 120000);
        expect(c['promisedAt'], '2026-12-06T21:00:00.000Z');
        expect(r.customerName, 'Ana Pérez');
        expect(r.created.order.status.wire, 'RECEIVED');
      },
    );

    test('vehículo y cliente nuevos: cliente → vehículo → orden, con matrícula normalizada', () async {
      final r = await submit(
        const NewOrderValues(
          plate: 'sbd-1357',
          brand: ' Toyota ',
          model: 'Hilux',
          year: '2018',
          customerFullName: ' Juan Gómez ',
          customerPhone: '099 123 456',
        ),
      );
      r as SubmitSuccess;
      expect(customers.creates.single, {
        'fullName': ' Juan Gómez ',
        'phone': '+59899123456',
      });
      final v = vehicles.creates.single;
      expect(v['customerId'], 'cust-1');
      expect(v['plate'], 'SBD1357');
      expect(v['year'], 2018);
      expect(orders.created.single['vehicleId'], 'veh-1');
      expect(
        orders.created.single['customerId'],
        'cust-1',
      ); // dueño actual del vehículo creado
      expect(r.customerName, 'Juan Gómez');
    });

    test('cliente existente + vehículo nuevo: no crea el cliente', () async {
      final r = await submit(
        const NewOrderValues(plate: 'ABC123'),
        mode: CustomerMode.existing,
        picked: const PickedCustomer(
          id: 'cust-7',
          fullName: 'Lucía',
          phone: '+59899000111',
        ),
      );
      r as SubmitSuccess;
      expect(customers.creates, isEmpty);
      expect(vehicles.creates.single['customerId'], 'cust-7');
      expect(r.customerName, 'Lucía');
    });

    test(
      'matrícula duplicada: error en el campo y el cliente creado se recuerda',
      () async {
        vehicles.nextCreateError = const ApiException(
          status: 409,
          code: 'VEHICLE_PLATE_DUPLICATE',
        );
        const v = NewOrderValues(
          plate: 'ABC123',
          customerFullName: 'Juan',
          customerPhone: '099 123 456',
        );
        final r = await submit(v);
        r as SubmitFailure;
        expect(r.stage, SubmitStage.vehicle);
        expect(r.plateDuplicate, isTrue);
        expect(
          r.fieldErrors['plate'],
          'Ya existe un vehículo activo con esa patente.',
        );
        expect(submitter.savedCustomer?.id, 'cust-1');
        expect(orders.created, isEmpty);
      },
    );

    test('reintento tras un fallo de orden: NO vuelve a crear cliente ni vehículo, misma clave', () async {
      const v = NewOrderValues(
        plate: 'ABC123',
        customerFullName: 'Juan',
        customerPhone: '099 123 456',
      );
      orders.nextCreateError = const ApiException.network();
      final first = await submit(v);
      expect((first as SubmitFailure).stage, SubmitStage.order);
      expect(customers.creates, hasLength(1));
      expect(vehicles.creates, hasLength(1));
      expect(submitter.savedVehicle?.id, 'veh-1');

      // El formulario pasa a "cliente existente" y el vehículo ya creado (como hace la pantalla).
      final second = await submit(
        v,
        vehicle: submitter.savedVehicle,
        mode: CustomerMode.existing,
        picked: const PickedCustomer(
          id: 'cust-1',
          fullName: 'Juan',
          phone: null,
        ),
      );
      second as SubmitSuccess;
      expect(customers.creates, hasLength(1));
      expect(vehicles.creates, hasLength(1));
      expect(orders.created, hasLength(2));
      expect(
        orders.created[0]['key'],
        orders.created[1]['key'],
      ); // mismo intento = misma clave
      expect(orders.created[0]['key'], isNotEmpty);
    });

    test('aunque no se pase el vehículo, un reintento reutiliza el vehículo ya creado', () async {
      const v = NewOrderValues(
        plate: 'ABC123',
        customerFullName: 'Juan',
        customerPhone: '099 123 456',
      );
      orders.nextCreateError = const ApiException(status: 503, code: null);
      await submit(v);
      final r = await submit(v);
      r as SubmitSuccess;
      expect(customers.creates, hasLength(1));
      expect(vehicles.creates, hasLength(1));
    });

    test('si cambió la matrícula, NO reutiliza el vehículo creado antes (crea el nuevo)', () async {
      orders.nextCreateError = const ApiException.network();
      const first = NewOrderValues(
        plate: 'ABC123',
        customerFullName: 'Juan',
        customerPhone: '099 123 456',
      );
      await submit(first);
      expect(vehicles.creates, hasLength(1));
      final r = await submit(
        first.copyWith(plate: 'XYZ999'),
        mode: CustomerMode.existing,
        picked: const PickedCustomer(
          id: 'cust-1',
          fullName: 'Juan',
          phone: null,
        ),
      );
      r as SubmitSuccess;
      expect(vehicles.creates, hasLength(2));
      expect(vehicles.creates.last['plate'], 'XYZ999');
      expect(orders.created.last['vehicleId'], 'veh-2');
    });

    test('tras un éxito se renueva la clave: la próxima orden no se confunde con esta', () async {
      await submit(
        const NewOrderValues(plate: 'SBD1357'),
        vehicle: existingVehicle,
      );
      await submit(
        const NewOrderValues(plate: 'SBD1357'),
        vehicle: existingVehicle,
      );
      expect(orders.created[0]['key'], isNot(orders.created[1]['key']));
    });

    test(
      'cuerpo editado tras un fallo: clave nueva (evita 422 KEY_REUSED)',
      () async {
        orders.nextCreateError = const ApiException.network();
        await submit(
          const NewOrderValues(plate: 'SBD1357', complaint: 'Ruido'),
          vehicle: existingVehicle,
        );
        await submit(
          const NewOrderValues(plate: 'SBD1357', complaint: 'Ruido y frenos'),
          vehicle: existingVehicle,
        );
        expect(orders.created[0]['key'], isNot(orders.created[1]['key']));
      },
    );

    test(
      '422 IDEMPOTENCY_KEY_REUSED: mensaje claro y clave renovada',
      () async {
        orders.nextCreateError = const ApiException(
          status: 422,
          code: 'IDEMPOTENCY_KEY_REUSED',
        );
        final r = await submit(
          const NewOrderValues(plate: 'SBD1357'),
          vehicle: existingVehicle,
        );
        r as SubmitFailure;
        expect(r.keyReused, isTrue);
        expect(r.message, contains('Los datos cambiaron'));
      },
    );

    test('errores de campo del servidor se mapean a los campos del formulario según la etapa', () async {
      customers.nextCreateError = const ApiException(
        status: 400,
        code: 'BAD_REQUEST',
        fieldErrors: [
          FieldError('phone', 'Teléfono inválido'),
          FieldError('fullName', 'Nombre inválido'),
        ],
      );
      const v = NewOrderValues(
        plate: 'ABC123',
        customerFullName: 'Juan',
        customerPhone: '099 123 456',
      );
      final r = await submit(v);
      r as SubmitFailure;
      expect(r.stage, SubmitStage.customer);
      expect(r.fieldErrors, {
        'customerPhone': 'Teléfono inválido',
        'customerFullName': 'Nombre inválido',
      });

      orders.nextCreateError = const ApiException(
        status: 400,
        code: 'BAD_REQUEST',
        fieldErrors: [
          FieldError('mileage', 'Kilometraje inválido'),
          FieldError('otro', 'x'),
        ],
      );
      final r2 = await submit(
        const NewOrderValues(plate: 'SBD1357'),
        vehicle: existingVehicle,
      );
      expect((r2 as SubmitFailure).fieldErrors, {
        'mileage': 'Kilometraje inválido',
      });
    });

    test('asignación: se intenta solo si se puede; si falla, la orden igual se creó', () async {
      final ok = await submit(
        const NewOrderValues(plate: 'SBD1357', assigneeId: 'm-ana'),
        vehicle: existingVehicle,
        canAssign: true,
      );
      expect((ok as SubmitSuccess).assignFailed, isFalse);
      expect(orders.assigned.single['membershipId'], 'm-ana');

      orders.assigned.clear();
      final noPerm = await submit(
        const NewOrderValues(plate: 'SBD1357', assigneeId: 'm-ana'),
        vehicle: existingVehicle,
      );
      expect((noPerm as SubmitSuccess).assignFailed, isFalse);
      expect(orders.assigned, isEmpty);

      orders.nextAssignError = const ApiException(
        status: 422,
        code: 'INVALID_ASSIGNEE',
      );
      final failed = await submit(
        const NewOrderValues(plate: 'SBD1357', assigneeId: 'm-ana'),
        vehicle: existingVehicle,
        canAssign: true,
      );
      expect((failed as SubmitSuccess).assignFailed, isTrue);
      expect(failed.created.order.id, startsWith('new-'));
    });

    test('un doble toque no lanza dos secuencias', () async {
      final a = submit(
        const NewOrderValues(plate: 'SBD1357'),
        vehicle: existingVehicle,
      );
      final b = submit(
        const NewOrderValues(plate: 'SBD1357'),
        vehicle: existingVehicle,
      );
      expect(await b, isNull);
      expect(await a, isA<SubmitSuccess>());
      expect(orders.created, hasLength(1));
    });

    test('reset borra lo recordado', () async {
      await submit(
        const NewOrderValues(
          plate: 'ABC123',
          customerFullName: 'Juan',
          customerPhone: '099 123 456',
        ),
      );
      expect(submitter.savedVehicle, isNotNull);
      submitter.reset();
      expect(submitter.savedVehicle, isNull);
      expect(submitter.savedCustomer, isNull);
    });
  });
}
