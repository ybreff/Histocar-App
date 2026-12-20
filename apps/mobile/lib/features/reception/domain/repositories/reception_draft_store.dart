import '../entities/reception_draft.dart';

/// Borrador guardado en el dispositivo: lo que el usuario escribió ([draft]), la versión del
/// servidor sobre la que lo empezó ([baseline], [baseVersion]) para poder fusionarlo si otra persona
/// guardó mientras tanto.
class StoredReceptionDraft {
  const StoredReceptionDraft({
    required this.draft,
    required this.baseline,
    required this.baseVersion,
  });

  final ReceptionDraft draft;
  final ReceptionDraft baseline;
  final int baseVersion;
}

/// Borrador local por usuario/taller y orden. Se borra al guardar bien o al descartar.
abstract interface class ReceptionDraftStore {
  Future<StoredReceptionDraft?> load(String identity, String orderId);
  Future<void> save(
    String identity,
    String orderId,
    StoredReceptionDraft draft,
  );
  Future<void> delete(String identity, String orderId);
}
