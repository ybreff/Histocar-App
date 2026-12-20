import '../../domain/entities/vehicle_entities.dart';

Vehicle vehicleFromJson(Map<String, dynamic> j) {
  final owner = j['customer'] as Map<String, dynamic>? ?? const {};
  return Vehicle(
    id: j['id'] as String,
    customerId: j['customerId'] as String? ?? owner['id'] as String? ?? '',
    ownerName: owner['fullName'] as String? ?? '',
    plate: j['plate'] as String,
    brand: j['brand'] as String?,
    model: j['model'] as String?,
    year: j['year'] as int?,
    vin: j['vin'] as String?,
    engine: j['engine'] as String?,
    fuelType: j['fuelType'] as String?,
    color: j['color'] as String?,
  );
}

MileageReading mileageReadingFromJson(Map<String, dynamic> j) => MileageReading(
  id: j['id'] as String,
  value: j['value'] as int,
  readAt: j['readAt'] as String,
  source: j['source'] as String? ?? '',
);
