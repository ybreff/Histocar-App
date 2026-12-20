class Vehicle {
  const Vehicle({
    required this.id,
    required this.customerId,
    required this.ownerName,
    required this.plate,
    this.brand,
    this.model,
    this.year,
    this.vin,
    this.engine,
    this.fuelType,
    this.color,
  });

  final String id;

  /// Dueño actual: la orden se crea a su nombre.
  final String customerId;
  final String ownerName;

  /// Normalizada (mayúsculas, sin espacios ni guiones).
  final String plate;
  final String? brand;
  final String? model;
  final int? year;
  final String? vin;
  final String? engine;
  final String? fuelType;
  final String? color;

  /// `Toyota Hilux 2018` (omite lo que falte).
  String get description => [
    brand,
    model,
    year?.toString(),
  ].whereType<String>().where((s) => s.isNotEmpty).join(' ');
}

/// Lectura de kilometraje de un vehículo.
class MileageReading {
  const MileageReading({
    required this.id,
    required this.value,
    required this.readAt,
    required this.source,
  });

  final String id;
  final int value;
  final String readAt;

  /// `RECEPTION`, `WORKSHOP_MANUAL`, `OWNER_PORTAL` o `IMPORT`.
  final String source;

  String get sourceLabel => switch (source) {
    'RECEPTION' => 'Recepción',
    'WORKSHOP_MANUAL' => 'Taller',
    'OWNER_PORTAL' => 'Cliente (enlace)',
    'IMPORT' => 'Importación',
    _ => source,
  };
}

/// Resultado de registrar un kilometraje (el servidor lo guarda aunque sea menor, pero avisa).
class MileageResult {
  const MileageResult({required this.reading, required this.decreased});

  final MileageReading reading;
  final bool decreased;
}
