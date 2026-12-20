import '../entities/vehicle_entities.dart';

abstract interface class VehiclesRepository {
  /// Vehículo activo con esa matrícula (se normaliza en el servidor), o `null`.
  Future<Vehicle?> findByPlate(String plate);

  Future<Vehicle> create({
    required String customerId,
    required String plate,
    String? brand,
    String? model,
    int? year,
  });

  /// Último kilometraje registrado, o `null` si no tiene lecturas.
  Future<int?> lastMileage(String vehicleId);

  Future<Vehicle> get(String id);

  /// Vehículos activos de un cliente.
  Future<List<Vehicle>> byCustomer(String customerId);

  /// Lecturas de kilometraje, la más reciente primero.
  Future<List<MileageReading>> readings(String vehicleId, {int limit = 10});

  /// Registra un kilometraje manual. Un valor menor al último se acepta pero se advierte.
  Future<MileageResult> addReading(String vehicleId, int value);
}
