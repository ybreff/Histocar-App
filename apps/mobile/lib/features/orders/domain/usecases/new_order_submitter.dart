import '../../../../core/i18n/api_error_messages.dart';
import '../../../../domain/phone.dart';
import '../../../../domain/plate.dart';
import '../../../customers/domain/entities/customer_entities.dart';
import '../../../vehicles/domain/entities/vehicle_entities.dart';
import '../logic/new_order_form.dart';
import '../../../../core/utils/idempotency_keys.dart';
import '../../../customers/domain/repositories/customers_repository.dart';
import '../../../vehicles/domain/repositories/vehicles_repository.dart';
import '../entities/order_requests.dart';
import '../repositories/orders_repository.dart';
import '../../../../core/error/api_exception.dart';

/// Etapa de la secuencia en la que se produjo un error.
enum SubmitStage { customer, vehicle, order }

sealed class SubmitResult {
  const SubmitResult();
}

final class SubmitSuccess extends SubmitResult {
  const SubmitSuccess({
    required this.created,
    required this.vehicle,
    required this.customerName,
    required this.assignFailed,
  });

  final CreatedOrder created;
  final Vehicle vehicle;
  final String customerName;

  /// La orden se creó pero no se pudo asignar (no falla la creación).
  final bool assignFailed;
}

final class SubmitFailure extends SubmitResult {
  const SubmitFailure({
    required this.stage,
    required this.message,
    this.fieldErrors = const {},
    this.plateDuplicate = false,
    this.keyReused = false,
  });

  final SubmitStage stage;

  /// Mensaje general (si no se pudo asignar a un campo).
  final String message;

  /// Errores del servidor mapeados a los campos del formulario.
  final Map<String, String> fieldErrors;
  final bool plateDuplicate;
  final bool keyReused;
}

/// Secuencia de "Nueva orden": cliente (si es nuevo) → vehículo (si es nuevo) → orden (→ asignación).
///
/// - Lo ya creado se recuerda ([savedCustomer], [savedVehicle]) y NO se vuelve a crear en el
///   reintento: el cliente nuevo pasa a ser el elegido y el vehículo nuevo se reutiliza.
/// - La orden usa una `Idempotency-Key` estable por intento ([IdempotencyKeys]).
/// - Un doble toque no lanza dos secuencias.
class NewOrderSubmitter {
  NewOrderSubmitter({
    required this.customers,
    required this.vehicles,
    required this.orders,
    IdempotencyKeys? keys,
  }) : keys = keys ?? IdempotencyKeys();

  final CustomersRepository customers;
  final VehiclesRepository vehicles;
  final OrdersRepository orders;
  final IdempotencyKeys keys;

  Customer? savedCustomer;
  Vehicle? savedVehicle;
  bool _inFlight = false;

  /// Nombres de la API → nombres del formulario, por etapa.
  static const _customerFields = {
    'fullName': 'customerFullName',
    'phone': 'customerPhone',
  };
  static const _vehicleFields = {
    'plate': 'plate',
    'brand': 'brand',
    'model': 'model',
    'year': 'year',
  };
  static const _orderFields = {
    'customerComplaint': 'complaint',
    'mileage': 'mileage',
    'promisedAt': 'promisedAt',
  };

  bool get inFlight => _inFlight;

  /// Vuelve a empezar (otra orden).
  void reset() {
    keys.renew();
    savedCustomer = null;
    savedVehicle = null;
  }

  /// [vehicle]: vehículo encontrado (existente o creado en un intento anterior).
  /// Devuelve `null` si ya hay una secuencia en curso (doble toque).
  Future<SubmitResult?> submit(
    NewOrderValues v, {
    required Vehicle? vehicle,
    required CustomerMode mode,
    required PickedCustomer? picked,
    required bool canAssign,
  }) async {
    if (_inFlight) return null;
    _inFlight = true;
    var stage = SubmitStage.order;
    try {
      // Un vehículo creado en un intento anterior se reutiliza solo si la matrícula no cambió.
      final reusable = savedVehicle?.plate == normalizePlate(v.plate)
          ? savedVehicle
          : null;
      var found = vehicle ?? reusable;
      var ownerName = found?.ownerName ?? '';

      if (found == null) {
        PickedCustomer? customer = mode == CustomerMode.existing
            ? picked
            : null;
        if (customer == null) {
          stage = SubmitStage.customer;
          final created = await customers.create(
            fullName: v.customerFullName,
            phone: normalizePhoneE164(v.customerPhone),
          );
          savedCustomer = created;
          customer = PickedCustomer(
            id: created.id,
            fullName: created.fullName,
            phone: created.phone,
          );
        }
        ownerName = customer.fullName;

        stage = SubmitStage.vehicle;
        final year = v.year.trim();
        found = await vehicles.create(
          customerId: customer.id,
          plate: normalizePlate(v.plate),
          brand: v.brand,
          model: v.model,
          year: year.isEmpty ? null : int.parse(year),
        );
        savedVehicle = found;
      }

      stage = SubmitStage.order;
      final km = v.mileage.trim();
      final body = <String, Object?>{
        'vehicleId': found.id,
        // La orden queda a nombre del dueño actual del vehículo (la API lo exige).
        'customerId': found.customerId,
        'complaint': v.complaint.trim(),
        'mileage': km.isEmpty ? null : int.parse(km),
        'promisedAt': v.promisedAt,
      };
      final created = await orders.create(
        vehicleId: found.id,
        customerId: found.customerId,
        complaint: v.complaint,
        mileage: km.isEmpty ? null : int.parse(km),
        promisedAt: v.promisedAt,
        idempotencyKey: keys.keyFor(body),
      );
      keys.renew();

      var assignFailed = false;
      final assignee = v.assigneeId;
      if (canAssign && assignee != null && assignee.isNotEmpty) {
        try {
          await orders.assign(created.order.id, assignee);
        } catch (_) {
          assignFailed = true;
        }
      }
      return SubmitSuccess(
        created: created,
        vehicle: found,
        customerName: ownerName.isEmpty
            ? created.order.customer.fullName
            : ownerName,
        assignFailed: assignFailed,
      );
    } catch (e) {
      return _failure(e, stage);
    } finally {
      _inFlight = false;
    }
  }

  SubmitFailure _failure(Object error, SubmitStage stage) {
    final api = asApiException(error);
    if (api.status == 422 && api.code == 'IDEMPOTENCY_KEY_REUSED') {
      keys.renew();
      return const SubmitFailure(
        stage: SubmitStage.order,
        message: 'Los datos cambiaron mientras se enviaba. Revisalos y volvé a crear la orden.',
        keyReused: true,
      );
    }
    if (stage == SubmitStage.vehicle &&
        api.status == 409 &&
        api.code == 'VEHICLE_PLATE_DUPLICATE') {
      return const SubmitFailure(
        stage: SubmitStage.vehicle,
        message: 'Ya existe un vehículo activo con esa patente.',
        fieldErrors: {'plate': 'Ya existe un vehículo activo con esa patente.'},
        plateDuplicate: true,
      );
    }
    final mapping = switch (stage) {
      SubmitStage.customer => _customerFields,
      SubmitStage.vehicle => _vehicleFields,
      SubmitStage.order => _orderFields,
    };
    final fieldErrors = <String, String>{};
    for (final f in api.fieldErrors) {
      final target = mapping[f.path.split('.').first];
      if (target != null) fieldErrors[target] = f.message;
    }
    return SubmitFailure(
      stage: stage,
      message: apiErrorMessage(api),
      fieldErrors: fieldErrors,
    );
  }
}
