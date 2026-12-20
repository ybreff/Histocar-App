import 'package:drift/drift.dart';

import '../../domain/entities/upload_job.dart';
import '../../domain/entities/evidence_entities.dart';
import '../../../../core/storage/app_database.dart';
import '../../domain/repositories/upload_queue_store.dart';

/// [UploadQueueStore] sobre drift.
class DriftUploadQueueStore implements UploadQueueStore {
  DriftUploadQueueStore(this._db);

  final AppDatabase _db;

  @override
  Future<void> put(UploadJob job) =>
      _db.into(_db.uploadJobs).insertOnConflictUpdate(_toRow(job));

  @override
  Future<UploadJob?> get(String id) async {
    final row = await (_db.select(
      _db.uploadJobs,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _fromRow(row);
  }

  @override
  Future<List<UploadJob>> all(String identity) async {
    final rows = await _query(identity).get();
    return rows.map(_fromRow).toList();
  }

  @override
  Future<void> delete(String id) =>
      (_db.delete(_db.uploadJobs)..where((t) => t.id.equals(id))).go();

  @override
  Stream<List<UploadJob>> watch(String identity) =>
      _query(identity).watch().map((rows) => rows.map(_fromRow).toList());

  SimpleSelectStatement<$UploadJobsTable, UploadJobRow> _query(
    String identity,
  ) => _db.select(_db.uploadJobs)
    ..where((t) => t.identity.equals(identity))
    ..orderBy([
      (t) => OrderingTerm.asc(t.createdAt),
      (t) => OrderingTerm.asc(t.id),
    ]);

  UploadJobsCompanion _toRow(UploadJob j) => UploadJobsCompanion.insert(
    id: j.id,
    identity: j.identity,
    orderId: j.orderId,
    path: j.path,
    fileName: j.fileName,
    mimeType: j.mimeType,
    sizeBytes: j.sizeBytes,
    stage: j.stage.wire,
    visibility: j.visibility.wire,
    createdAt: j.createdAt,
    status: j.status.name,
    attempts: Value(j.attempts),
    urlAttempt: Value(j.urlAttempt),
    prepared: Value(j.prepared),
    evidenceId: Value(j.evidenceId),
    errorCode: Value(j.errorCode),
    errorMessage: Value(j.errorMessage),
  );

  UploadJob _fromRow(UploadJobRow r) => UploadJob(
    id: r.id,
    identity: r.identity,
    orderId: r.orderId,
    path: r.path,
    fileName: r.fileName,
    mimeType: r.mimeType,
    sizeBytes: r.sizeBytes,
    stage: EvidenceStage.parse(r.stage),
    visibility: EvidenceVisibility.parse(r.visibility),
    createdAt: r.createdAt,
    status: UploadJobStatus.values.firstWhere(
      (s) => s.name == r.status,
      orElse: () => UploadJobStatus.queued,
    ),
    attempts: r.attempts,
    urlAttempt: r.urlAttempt,
    prepared: r.prepared,
    evidenceId: r.evidenceId,
    errorCode: r.errorCode,
    errorMessage: r.errorMessage,
  );
}
