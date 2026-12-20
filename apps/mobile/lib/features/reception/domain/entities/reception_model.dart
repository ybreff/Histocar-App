/// Recepción del vehículo (ADR-018). Espejo de `contracts/src/reception/reception.ts`.
library;

/// Formato versionado del checklist: lista fija de ítems estándar (`key` estable, no se traduce).
const receptionChecklistVersion = 1;

enum ChecklistKey {
  luces('luces', 'Luces'),
  espejos('espejos', 'Espejos'),
  parabrisas('parabrisas', 'Parabrisas y lunas'),
  limpiaparabrisas('limpiaparabrisas', 'Limpiaparabrisas'),
  neumaticos('neumaticos', 'Neumáticos'),
  tazasLlantas('tazas_llantas', 'Tazas y llantas'),
  ruedaAuxiliar('rueda_auxiliar', 'Rueda auxiliar'),
  gatoYLlave('gato_y_llave', 'Gato y llave de ruedas'),
  radio('radio', 'Radio y multimedia'),
  aireAcondicionado('aire_acondicionado', 'Aire acondicionado'),
  tableroTestigos('tablero_testigos', 'Tablero y testigos'),
  tapizado('tapizado', 'Tapizado'),
  alfombras('alfombras', 'Alfombras'),
  documentacion('documentacion', 'Documentación del vehículo'),
  otros('otros', 'Otros');

  const ChecklistKey(this.wire, this.label);

  final String wire;
  final String label;

  static ChecklistKey? tryParse(String? wire) {
    for (final k in values) {
      if (k.wire == wire) return k;
    }
    return null;
  }
}

enum ChecklistState {
  ok('OK', 'Bien'),
  attention('ATTENTION', 'Atención'),
  missing('MISSING', 'Falta'),
  notApplicable('NA', 'No aplica');

  const ChecklistState(this.wire, this.label);

  final String wire;
  final String label;

  static ChecklistState? tryParse(String? wire) {
    for (final s in values) {
      if (s.wire == wire) return s;
    }
    return null;
  }
}

enum DamageZone {
  front('FRONT', 'Frente'),
  rear('REAR', 'Parte trasera'),
  left('LEFT', 'Lateral izquierdo'),
  right('RIGHT', 'Lateral derecho'),
  roof('ROOF', 'Techo'),
  interior('INTERIOR', 'Interior'),
  wheels('WHEELS', 'Ruedas');

  const DamageZone(this.wire, this.label);

  final String wire;
  final String label;

  static DamageZone? tryParse(String? wire) {
    for (final z in values) {
      if (z.wire == wire) return z;
    }
    return null;
  }
}

enum DamageType {
  scratch('SCRATCH', 'Rayón'),
  dent('DENT', 'Abolladura'),
  broken('BROKEN', 'Roto'),
  missing('MISSING', 'Faltante'),
  other('OTHER', 'Otro');

  const DamageType(this.wire, this.label);

  final String wire;
  final String label;

  static DamageType? tryParse(String? wire) {
    for (final t in values) {
      if (t.wire == wire) return t;
    }
    return null;
  }
}

const receptionMaxDamages = 50;
const receptionMaxBelongings = 1000;
const receptionMaxNote = 200;
const receptionMaxFuelLevel = 8;
const maxMileage = 9999999;

/// Firma (PNG): ≤ 300 KB, lado entre 32 y 2048 px.
const signatureMaxBytes = 300 * 1024;
const signatureMinSidePx = 32;

class ChecklistEntry {
  const ChecklistEntry(this.state, [this.note]);

  final ChecklistState state;
  final String? note;

  @override
  bool operator ==(Object other) =>
      other is ChecklistEntry && other.state == state && other.note == note;

  @override
  int get hashCode => Object.hash(state, note);
}

class Damage {
  const Damage({required this.zone, required this.type, this.note});

  final DamageZone zone;
  final DamageType type;
  final String? note;

  @override
  bool operator ==(Object other) =>
      other is Damage &&
      other.zone == zone &&
      other.type == type &&
      other.note == note;

  @override
  int get hashCode => Object.hash(zone, type, note);
}

/// Recepción tal como la devuelve la API (`GET`/`PUT`/`sign`).
class Reception {
  const Reception({
    required this.exists,
    required this.version,
    required this.mileage,
    required this.fuelLevel,
    required this.checklist,
    required this.damages,
    required this.belongings,
    required this.signed,
    required this.signedAt,
    required this.signedByName,
    required this.signatureUrl,
    required this.contentHash,
  });

  /// `false` si la orden todavía no tiene recepción (el resto va vacío).
  final bool exists;

  /// Control optimista (`If-Match`): 0 si no existe.
  final int version;
  final int? mileage;
  final int? fuelLevel;
  final Map<ChecklistKey, ChecklistEntry> checklist;
  final List<Damage> damages;
  final String? belongings;
  final bool signed;
  final String? signedAt;
  final String? signedByName;

  /// URL firmada de lectura (10 min) del PNG de la firma.
  final String? signatureUrl;

  /// SHA-256 del contenido firmado.
  final String? contentHash;

  /// `1a2b3c4d…9f8e7d6c`.
  String? get shortHash {
    final h = contentHash;
    return h == null || h.length < 16
        ? h
        : '${h.substring(0, 8)}…${h.substring(h.length - 8)}';
  }
}
