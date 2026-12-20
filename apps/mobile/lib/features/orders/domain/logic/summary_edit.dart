import '../entities/order_entities.dart';
import '../entities/order_requests.dart';

const maxComplaintLength = 4000;
const maxDiagnosisLength = 8000;
const maxPublicNoteLength = 2000;

/// Valores del formulario de resumen. `promisedAt` es un instante ISO (UTC) o null.
class SummaryEdits {
  const SummaryEdits({
    required this.complaint,
    required this.diagnosis,
    required this.publicNote,
    required this.promisedAt,
  });

  final String complaint;
  final String diagnosis;
  final String publicNote;
  final String? promisedAt;

  factory SummaryEdits.fromOrder(WorkOrderDetail o) => SummaryEdits(
    complaint: o.customerComplaint ?? '',
    diagnosis: o.diagnosis ?? '',
    publicNote: o.publicNote ?? '',
    promisedAt: o.promisedAt,
  );
}

/// Texto vacío o solo espacios = sin valor (`null`), como hace el panel web.
String? normalizeText(String text) {
  final t = text.trim();
  return t.isEmpty ? null : t;
}

bool _sameInstant(String? a, String? b) {
  if (a == null || b == null) return a == b;
  return DateTime.parse(a).isAtSameMomentAs(DateTime.parse(b));
}

/// Solo los campos que cambiaron respecto de [original]. Vacío = "sin cambios".
OrderPatch buildSummaryPatch(WorkOrderDetail original, SummaryEdits edits) {
  final fields = <String, Object?>{};
  if (normalizeText(edits.complaint) !=
      normalizeText(original.customerComplaint ?? '')) {
    fields['customerComplaint'] = normalizeText(edits.complaint);
  }
  if (normalizeText(edits.diagnosis) !=
      normalizeText(original.diagnosis ?? '')) {
    fields['diagnosis'] = normalizeText(edits.diagnosis);
  }
  if (normalizeText(edits.publicNote) !=
      normalizeText(original.publicNote ?? '')) {
    fields['publicNote'] = normalizeText(edits.publicNote);
  }
  if (!_sameInstant(edits.promisedAt, original.promisedAt)) {
    fields['promisedAt'] = edits.promisedAt;
  }
  return OrderPatch(fields);
}

/// Errores por campo (clave = nombre del campo de la API). Vacío = válido.
Map<String, String> validateSummary(SummaryEdits e) {
  final errors = <String, String>{};
  if (e.complaint.trim().length > maxComplaintLength) {
    errors['customerComplaint'] = 'Máximo $maxComplaintLength caracteres.';
  }
  if (e.diagnosis.trim().length > maxDiagnosisLength) {
    errors['diagnosis'] = 'Máximo $maxDiagnosisLength caracteres.';
  }
  if (e.publicNote.trim().length > maxPublicNoteLength) {
    errors['publicNote'] = 'Máximo $maxPublicNoteLength caracteres.';
  }
  return errors;
}
