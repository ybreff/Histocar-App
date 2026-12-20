import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/repositories/reception_draft_store.dart';
import '../../../../core/storage/app_database.dart';
import '../mappers/reception_mappers.dart';

/// [ReceptionDraftStore] sobre drift.
class DriftReceptionDraftStore implements ReceptionDraftStore {
  DriftReceptionDraftStore(this._db);

  final AppDatabase _db;

  @override
  Future<StoredReceptionDraft?> load(String identity, String orderId) async {
    final row =
        await (_db.select(_db.receptionDrafts)..where(
              (t) => t.identity.equals(identity) & t.orderId.equals(orderId),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    try {
      return StoredReceptionDraft(
        draft: receptionDraftFromJson(
          jsonDecode(row.draftJson) as Map<String, dynamic>,
        ),
        baseline: receptionDraftFromJson(
          jsonDecode(row.baselineJson) as Map<String, dynamic>,
        ),
        baseVersion: row.baseVersion,
      );
    } catch (_) {
      // Borrador corrupto: se ignora (vale más empezar de nuevo que fallar al abrir la orden).
      return null;
    }
  }

  @override
  Future<void> save(String identity, String orderId, StoredReceptionDraft d) =>
      _db
          .into(_db.receptionDrafts)
          .insertOnConflictUpdate(
            ReceptionDraftsCompanion.insert(
              identity: identity,
              orderId: orderId,
              draftJson: jsonEncode(receptionDraftToJson(d.draft)),
              baselineJson: jsonEncode(receptionDraftToJson(d.baseline)),
              baseVersion: d.baseVersion,
              updatedAt: DateTime.now(),
            ),
          );

  @override
  Future<void> delete(String identity, String orderId) =>
      (_db.delete(_db.receptionDrafts)..where(
            (t) => t.identity.equals(identity) & t.orderId.equals(orderId),
          ))
          .go();
}
