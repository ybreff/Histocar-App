import 'dart:convert';

import 'reception_model.dart';

/// Borrador editable de la recepción. Es lo que el usuario va completando; se guarda en el
/// dispositivo mientras edita y se envía con `PUT` (reemplazo total) al guardar.
class ReceptionDraft {
  const ReceptionDraft({
    this.mileage = '',
    this.fuel,
    this.checklist = const {},
    this.damages = const [],
    this.belongings = '',
  });

  /// Texto tal como se escribe (solo dígitos); vacío = sin informar.
  final String mileage;
  final int? fuel;

  /// Solo los ítems revisados; lo no revisado queda fuera ("Sin registrar").
  final Map<ChecklistKey, ChecklistEntry> checklist;
  final List<Damage> damages;
  final String belongings;

  factory ReceptionDraft.fromReception(Reception r) => ReceptionDraft(
    mileage: r.mileage?.toString() ?? '',
    fuel: r.fuelLevel,
    checklist: Map.of(r.checklist),
    damages: List.of(r.damages),
    belongings: r.belongings ?? '',
  );

  ReceptionDraft copyWith({
    String? mileage,
    int? Function()? fuel,
    Map<ChecklistKey, ChecklistEntry>? checklist,
    List<Damage>? damages,
    String? belongings,
  }) => ReceptionDraft(
    mileage: mileage ?? this.mileage,
    fuel: fuel != null ? fuel() : this.fuel,
    checklist: checklist ?? this.checklist,
    damages: damages ?? this.damages,
    belongings: belongings ?? this.belongings,
  );

  /// Cambia el estado de un ítem; `null` lo deja "sin registrar". Conserva la nota.
  ReceptionDraft withState(ChecklistKey key, ChecklistState? state) {
    final next = Map.of(checklist);
    if (state == null) {
      next.remove(key);
    } else {
      next[key] = ChecklistEntry(state, checklist[key]?.note);
    }
    return copyWith(checklist: next);
  }

  /// Nota de un ítem (solo si ya tiene estado). Texto vacío = sin nota.
  ReceptionDraft withNote(ChecklistKey key, String note) {
    final current = checklist[key];
    if (current == null) return this;
    final next = Map.of(checklist)..[key] = ChecklistEntry(current.state, note);
    return copyWith(checklist: next);
  }

  /// "Marcar lo pendiente como Bien": los ítems sin revisar pasan a OK; no toca los revisados.
  ReceptionDraft markPendingOk() {
    final next = Map.of(checklist);
    for (final k in ChecklistKey.values) {
      next.putIfAbsent(k, () => const ChecklistEntry(ChecklistState.ok));
    }
    return copyWith(checklist: next);
  }

  int get reviewedCount => checklist.length;

  /// Forma canónica: texto recortado, notas vacías = sin nota. Sirve para comparar.
  ReceptionDraft normalized() => ReceptionDraft(
    mileage: mileage.trim(),
    fuel: fuel,
    checklist: {
      for (final e in checklist.entries)
        e.key: ChecklistEntry(e.value.state, _noteOrNull(e.value.note)),
    },
    damages: [
      for (final d in damages)
        Damage(zone: d.zone, type: d.type, note: _noteOrNull(d.note)),
    ],
    belongings: belongings.trim(),
  );

  static String? _noteOrNull(String? n) {
    final t = n?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  /// ¿Mismo contenido que [other] (ignorando espacios y notas vacías)?
  bool sameContentAs(ReceptionDraft other) =>
      _canonical(this) == _canonical(other);

  static String _canonical(ReceptionDraft d) =>
      jsonEncode(d.normalized()._content());

  // --- validación ---

  /// Errores por campo: `mileage`, `belongings`, `damages`, `note:<clave>`, `damageNote:<n>`.
  Map<String, String> validate() {
    final errors = <String, String>{};
    final m = mileage.trim();
    if (m.isNotEmpty) {
      final v = RegExp(r'^\d+$').hasMatch(m) ? int.tryParse(m) : null;
      if (v == null || v > maxMileage) {
        errors['mileage'] = 'Ingresá solo números (hasta $maxMileage).';
      }
    }
    if (belongings.trim().length > receptionMaxBelongings) {
      errors['belongings'] =
          'Usá como máximo $receptionMaxBelongings caracteres.';
    }
    for (final e in checklist.entries) {
      if ((e.value.note?.trim().length ?? 0) > receptionMaxNote) {
        errors['note:${e.key.wire}'] = 'Máximo $receptionMaxNote caracteres.';
      }
    }
    if (damages.length > receptionMaxDamages) {
      errors['damages'] = 'Se admiten hasta $receptionMaxDamages daños.';
    }
    for (var i = 0; i < damages.length; i++) {
      if ((damages[i].note?.trim().length ?? 0) > receptionMaxNote) {
        errors['damageNote:$i'] = 'Máximo $receptionMaxNote caracteres.';
      }
    }
    return errors;
  }

  /// Cuerpo de `PUT /reception` (reemplazo total: lo que no se envía queda vacío). Los ítems van
  /// en el orden estándar; las notas se recortan y las vacías se omiten.
  Map<String, Object?> toRequest() {
    final m = mileage.trim();
    final b = belongings.trim();
    return {
      'mileage': m.isEmpty ? null : int.parse(m),
      'fuelLevel': fuel,
      'checklist': [
        for (final k in ChecklistKey.values)
          if (checklist[k] != null)
            {
              'key': k.wire,
              'state': checklist[k]!.state.wire,
              if (_noteOrNull(checklist[k]!.note) != null)
                'note': _noteOrNull(checklist[k]!.note),
            },
      ],
      'damages': [
        for (final d in damages)
          {
            'zone': d.zone.wire,
            'type': d.type.wire,
            if (_noteOrNull(d.note) != null) 'note': _noteOrNull(d.note),
          },
      ],
      'belongings': b.isEmpty ? null : b,
    };
  }

  /// Contenido comparable del borrador (clave de [sameContentAs]); no es el formato de persistencia.
  Map<String, Object?> _content() => {
    'mileage': mileage,
    'fuel': fuel,
    'checklist': {
      for (final k in ChecklistKey.values)
        if (checklist[k] != null)
          k.wire: {
            'state': checklist[k]!.state.wire,
            'note': checklist[k]!.note,
          },
    },
    'damages': [
      for (final d in damages)
        {'zone': d.zone.wire, 'type': d.type.wire, 'note': d.note},
    ],
    'belongings': belongings,
  };
}

/// Fusiona el borrador del usuario con una versión nueva del servidor (otra persona guardó
/// mientras editaba). Por campo: lo que el usuario NO tocó (igual a [oldBaseline]) toma el valor
/// nuevo del servidor; lo que tocó se conserva. Equivale al `keepDirtyValues` del panel web.
ReceptionDraft mergeDraft({
  required ReceptionDraft oldBaseline,
  required ReceptionDraft draft,
  required ReceptionDraft newServer,
}) {
  final base = oldBaseline.normalized();
  final mine = draft.normalized();

  final checklist = <ChecklistKey, ChecklistEntry>{};
  for (final k in ChecklistKey.values) {
    final untouched = mine.checklist[k] == base.checklist[k];
    final entry = untouched ? newServer.checklist[k] : draft.checklist[k];
    if (entry != null) checklist[k] = entry;
  }
  return ReceptionDraft(
    mileage: mine.mileage == base.mileage ? newServer.mileage : draft.mileage,
    fuel: mine.fuel == base.fuel ? newServer.fuel : draft.fuel,
    checklist: checklist,
    damages: _listEq(mine.damages, base.damages)
        ? newServer.damages
        : draft.damages,
    belongings: mine.belongings == base.belongings
        ? newServer.belongings
        : draft.belongings,
  );
}

bool _listEq(List<Damage> a, List<Damage> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
