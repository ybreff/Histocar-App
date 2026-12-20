import '../../domain/entities/reception_model.dart';
import '../../domain/entities/reception_draft.dart';

Reception receptionFromJson(Map<String, dynamic> j) {
  final checklist = <ChecklistKey, ChecklistEntry>{};
  for (final i in (j['checklist'] as List? ?? const [])) {
    final m = i as Map<String, dynamic>;
    final key = ChecklistKey.tryParse(m['key'] as String?);
    final state = ChecklistState.tryParse(m['state'] as String?);
    // Un ítem desconocido (lista más nueva en el servidor) se ignora en vez de romper la pantalla.
    if (key != null && state != null) {
      checklist[key] = ChecklistEntry(state, m['note'] as String?);
    }
  }
  final damages = <Damage>[];
  for (final d in (j['damages'] as List? ?? const [])) {
    final m = d as Map<String, dynamic>;
    final zone = DamageZone.tryParse(m['zone'] as String?);
    final type = DamageType.tryParse(m['type'] as String?);
    if (zone != null && type != null) {
      damages.add(Damage(zone: zone, type: type, note: m['note'] as String?));
    }
  }
  return Reception(
    exists: j['exists'] as bool? ?? false,
    version: j['version'] as int? ?? 0,
    mileage: j['mileage'] as int?,
    fuelLevel: j['fuelLevel'] as int?,
    checklist: checklist,
    damages: damages,
    belongings: j['belongings'] as String?,
    signed: j['signed'] as bool? ?? false,
    signedAt: j['signedAt'] as String?,
    signedByName: j['signedByName'] as String?,
    signatureUrl: j['signatureUrl'] as String?,
    contentHash: j['contentHash'] as String?,
  );
}

ReceptionDraft receptionDraftFromJson(Map<String, dynamic> j) {
  final checklist = <ChecklistKey, ChecklistEntry>{};
  for (final e in ((j['checklist'] as Map?) ?? const {}).entries) {
    final key = ChecklistKey.tryParse(e.key as String);
    final v = e.value as Map;
    final state = ChecklistState.tryParse(v['state'] as String?);
    if (key != null && state != null) {
      checklist[key] = ChecklistEntry(state, v['note'] as String?);
    }
  }
  final damages = <Damage>[];
  for (final d in ((j['damages'] as List?) ?? const [])) {
    final m = d as Map;
    final zone = DamageZone.tryParse(m['zone'] as String?);
    final type = DamageType.tryParse(m['type'] as String?);
    if (zone != null && type != null) {
      damages.add(Damage(zone: zone, type: type, note: m['note'] as String?));
    }
  }
  return ReceptionDraft(
    mileage: j['mileage'] as String? ?? '',
    fuel: j['fuel'] as int?,
    checklist: checklist,
    damages: damages,
    belongings: j['belongings'] as String? ?? '',
  );
}

/// Formato de persistencia local del borrador (`reception_drafts.draft_json`).
Map<String, Object?> receptionDraftToJson(ReceptionDraft d) => {
  'mileage': d.mileage,
  'fuel': d.fuel,
  'checklist': {
    for (final k in ChecklistKey.values)
      if (d.checklist[k] != null)
        k.wire: {
          'state': d.checklist[k]!.state.wire,
          'note': d.checklist[k]!.note,
        },
  },
  'damages': [
    for (final x in d.damages)
      {'zone': x.zone.wire, 'type': x.type.wire, 'note': x.note},
  ],
  'belongings': d.belongings,
};
