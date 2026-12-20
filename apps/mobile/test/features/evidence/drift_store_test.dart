import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/storage/app_database.dart';
import 'package:gestiontm_mobile/features/evidence/domain/entities/upload_job.dart';
import 'package:gestiontm_mobile/features/evidence/domain/entities/evidence_entities.dart';
import 'package:gestiontm_mobile/features/evidence/data/datasources/drift_upload_queue_store.dart';

UploadJob job(String id, {String identity = 'u1/w1', DateTime? at}) =>
    UploadJob(
      id: id,
      identity: identity,
      orderId: 'order-1',
      path: '/app/uploads/$id.jpg',
      fileName: '$id.jpg',
      mimeType: 'image/jpeg',
      sizeBytes: 1234,
      stage: EvidenceStage.diagnosis,
      visibility: EvidenceVisibility.shared,
      createdAt: at ?? DateTime.utc(2026, 12, 5, 12),
    );

void main() {
  late AppDatabase db;
  late DriftUploadQueueStore store;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = DriftUploadQueueStore(db);
  });
  tearDown(() => db.close());

  test('guarda y recupera todos los campos', () async {
    final j = job('a')
      ..status = UploadJobStatus.confirming
      ..attempts = 3
      ..urlAttempt = 2
      ..prepared = true
      ..evidenceId = 'ev1'
      ..errorCode = 'X'
      ..errorMessage = 'msg';
    await store.put(j);
    final r = (await store.get('a'))!;
    expect(r.identity, 'u1/w1');
    expect(r.orderId, 'order-1');
    expect(r.path, '/app/uploads/a.jpg');
    expect(r.mimeType, 'image/jpeg');
    expect(r.sizeBytes, 1234);
    expect(r.stage, EvidenceStage.diagnosis);
    expect(r.visibility, EvidenceVisibility.shared);
    expect(r.status, UploadJobStatus.confirming);
    expect(r.attempts, 3);
    expect(r.urlAttempt, 2);
    expect(r.prepared, isTrue);
    expect(r.evidenceId, 'ev1');
    expect(r.errorCode, 'X');
    expect(r.errorMessage, 'msg');
    expect(r.createdAt.toUtc(), DateTime.utc(2026, 12, 5, 12));
  });

  test(
    'NO persiste la URL firmada (credencial de escritura temporal)',
    () async {
      final j = job('a')
        ..evidenceId = 'ev1'
        ..uploadUrl = 'https://storage/secret-signed'
        ..headers = {'Content-Type': 'image/jpeg'}
        ..expiresAt = DateTime.utc(2030);
      await store.put(j);
      final r = (await store.get('a'))!;
      expect(r.uploadUrl, isNull);
      expect(r.hasTicket, isFalse);
      expect(r.evidenceId, 'ev1');
    },
  );

  test('put reemplaza (upsert) y delete elimina', () async {
    await store.put(job('a'));
    await store.put(job('a')..attempts = 4);
    expect((await store.all('u1/w1')), hasLength(1));
    expect((await store.get('a'))!.attempts, 4);
    await store.delete('a');
    expect(await store.get('a'), isNull);
  });

  test('all: filtra por identidad y ordena por antigüedad', () async {
    await store.put(job('nuevo', at: DateTime.utc(2026, 12, 5, 13)));
    await store.put(job('viejo', at: DateTime.utc(2026, 12, 5, 11)));
    await store.put(job('ajeno', identity: 'u2/w2'));
    expect((await store.all('u1/w1')).map((j) => j.id), ['viejo', 'nuevo']);
    expect((await store.all('u2/w2')).map((j) => j.id), ['ajeno']);
  });

  test('watch emite al cambiar', () async {
    final emissions = <List<String>>[];
    final sub = store
        .watch('u1/w1')
        .listen((l) => emissions.add([for (final j in l) j.id]));
    await pumpEventQueue();
    await store.put(job('a'));
    await pumpEventQueue();
    await store.delete('a');
    await pumpEventQueue();
    await sub.cancel();
    expect(emissions.first, isEmpty);
    expect(emissions, anyElement(equals(['a'])));
    expect(emissions.last, isEmpty);
  });

  test('estado desconocido en disco vuelve a "en cola" (no rompe)', () async {
    await store.put(job('a'));
    await db.customStatement(
      "UPDATE upload_jobs SET status = 'inventado' WHERE id = 'a'",
    );
    expect((await store.get('a'))!.status, UploadJobStatus.queued);
  });
}
