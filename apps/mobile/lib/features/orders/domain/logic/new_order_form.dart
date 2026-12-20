import '../../../../domain/phone.dart';
import '../../../../domain/plate.dart';
import '../../../reception/domain/entities/reception_model.dart'
    show maxMileage;

const complaintMax = 4000;

/// Cliente de la orden: uno existente o uno nuevo con nombre y teléfono.
enum CustomerMode { existing, newCustomer }

/// Cliente elegido de la lista (existente).
class PickedCustomer {
  const PickedCustomer({
    required this.id,
    required this.fullName,
    required this.phone,
  });

  final String id;
  final String fullName;
  final String? phone;
}

/// Valores del formulario de "Nueva orden", tal como se escriben.
class NewOrderValues {
  const NewOrderValues({
    this.plate = '',
    this.brand = '',
    this.model = '',
    this.year = '',
    this.customerFullName = '',
    this.customerPhone = '',
    this.complaint = '',
    this.mileage = '',
    this.promisedAt,
    this.assigneeId,
  });

  final String plate;
  final String brand;
  final String model;
  final String year;
  final String customerFullName;
  final String customerPhone;
  final String complaint;
  final String mileage;

  /// Instante ISO (UTC) o null.
  final String? promisedAt;

  /// Id de membresía; null = sin asignar.
  final String? assigneeId;

  NewOrderValues copyWith({
    String? plate,
    String? brand,
    String? model,
    String? year,
    String? customerFullName,
    String? customerPhone,
    String? complaint,
    String? mileage,
    String? Function()? promisedAt,
    String? Function()? assigneeId,
  }) => NewOrderValues(
    plate: plate ?? this.plate,
    brand: brand ?? this.brand,
    model: model ?? this.model,
    year: year ?? this.year,
    customerFullName: customerFullName ?? this.customerFullName,
    customerPhone: customerPhone ?? this.customerPhone,
    complaint: complaint ?? this.complaint,
    mileage: mileage ?? this.mileage,
    promisedAt: promisedAt != null ? promisedAt() : this.promisedAt,
    assigneeId: assigneeId != null ? assigneeId() : this.assigneeId,
  );
}

/// Errores por campo (`plate`, `brand`, `model`, `year`, `customer`, `customerFullName`,
/// `customerPhone`, `complaint`, `mileage`). Vacío = válido.
///
/// Qué es obligatorio depende del contexto: con un vehículo encontrado no se piden marca/modelo ni
/// cliente (el dueño es el del vehículo); sin vehículo se pide un cliente (existente o nuevo con
/// nombre + teléfono). Mismas reglas que `schema.ts` del panel web.
Map<String, String> validateNewOrder(
  NewOrderValues v, {
  required bool hasVehicle,
  required CustomerMode mode,
  required PickedCustomer? picked,
  DateTime? now,
}) {
  final errors = <String, String>{};
  final plate = v.plate.trim();
  if (plate.isEmpty) {
    errors['plate'] = 'Completá este campo.';
  } else if (!isValidPlate(normalizePlate(plate))) {
    errors['plate'] = 'Ingresá una patente válida (3 a 10 letras o números).';
  }
  if (v.brand.trim().length > 80) {
    errors['brand'] = 'Usá como máximo 80 caracteres.';
  }
  if (v.model.trim().length > 80) {
    errors['model'] = 'Usá como máximo 80 caracteres.';
  }

  final year = v.year.trim();
  if (year.isNotEmpty) {
    final y = RegExp(r'^\d+$').hasMatch(year) ? int.tryParse(year) : null;
    final maxYear = (now ?? DateTime.now()).year + 1;
    if (y == null || y < 1900 || y > maxYear) {
      errors['year'] = 'Ingresá un año válido (entre 1900 y el año próximo).';
    }
  }
  if (v.complaint.trim().length > complaintMax) {
    errors['complaint'] = 'Usá como máximo $complaintMax caracteres.';
  }
  final km = v.mileage.trim();
  if (km.isNotEmpty) {
    final n = RegExp(r'^\d+$').hasMatch(km) ? int.tryParse(km) : null;
    if (n == null || n > maxMileage) {
      errors['mileage'] = 'Ingresá un número entero entre 0 y $maxMileage.';
    }
  }

  if (!hasVehicle) {
    if (mode == CustomerMode.existing) {
      if (picked == null) {
        errors['customer'] = 'Elegí un cliente o creá uno nuevo.';
      }
    } else {
      final name = v.customerFullName.trim();
      if (name.isEmpty) {
        errors['customerFullName'] = 'Completá este campo.';
      } else if (name.length > 200) {
        errors['customerFullName'] = 'Usá como máximo 200 caracteres.';
      }
      if (v.customerPhone.trim().isEmpty) {
        errors['customerPhone'] = 'Completá este campo.';
      } else if (!isValidPhone(v.customerPhone)) {
        errors['customerPhone'] =
            'Ingresá un teléfono válido, por ejemplo 099 123 456.';
      }
    }
  }
  return errors;
}

/// Motivos frecuentes de ingreso (acceso rápido con un toque).
const complaintChips = [
  'Service general',
  'Ruido',
  'Frenos',
  'Luces',
  'Aceite y filtros',
  'Batería',
  'Neumáticos',
  'Aire acondicionado',
];

/// Agrega un motivo al texto separado por coma (`"Ruido, Frenos"`) sin duplicar (sin distinguir
/// mayúsculas). Si ya estaba, devuelve el texto tal cual.
String appendChip(String text, String chip) {
  String norm(String s) => s.trim().toLowerCase();
  final existing = text
      .split(RegExp(r'[,;\n]+'))
      .map(norm)
      .where((s) => s.isNotEmpty);
  if (existing.contains(norm(chip))) return text;
  final base = text.replaceFirst(RegExp(r'[\s,;]+$'), '');
  return base.isEmpty ? chip : '$base, $chip';
}
