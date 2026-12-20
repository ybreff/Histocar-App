import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/storage/app_database.dart';
import 'package:gestiontm_mobile/features/reception/domain/repositories/reception_draft_store.dart';
import 'package:gestiontm_mobile/features/reception/domain/entities/reception_draft.dart';
import 'package:gestiontm_mobile/features/reception/domain/entities/reception_model.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:gestiontm_mobile/features/reception/data/datasources/drift_reception_draft_store.dart';

StoredReceptionDraft stored({String belongings = 'x', int version = 2}) =>
    StoredReceptionDraft(
      draft: ReceptionDraft(mileage: '10', fuel: 3, belongings: belongings)
          .withState(ChecklistKey.luces, ChecklistState.attention)
          .withNote(ChecklistKey.luces, 'nota')
          .copyWith(
            damages: [
              const Damage(zone: DamageZone.roof, type: DamageType.dent),
            ],
          ),
      baseline: const ReceptionDraft(mileage: '5'),
      baseVersion: version,
    );

void main() {
  late AppDatabase db;
  late DriftReceptionDraftStore store;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = DriftReceptionDraftStore(db);
  });
  tearDown(() => db.close());

  test('guarda y recupera borrador, línea base y versión', () async {
    await store.save('u1/w1', 'o1', stored());
    final r = (await store.load('u1/w1', 'o1'))!;
    expect(r.baseVersion, 2);
    expect(r.baseline.mileage, '5');
    expect(r.draft.mileage, '10');
    expect(r.draft.fuel, 3);
    expect(r.draft.checklist[ChecklistKey.luces]!.note, 'nota');
    expect(r.draft.damages.single.zone, DamageZone.roof);
    expect(r.draft.belongings, 'x');
  });

  test(
    'es por usuario/taller y por orden; guardar de nuevo reemplaza',
    () async {
      await store.save('u1/w1', 'o1', stored(belongings: 'a'));
      await store.save('u1/w1', 'o1', stored(belongings: 'b'));
      await store.save('u2/w2', 'o1', stored(belongings: 'otro'));
      await store.save('u1/w1', 'o2', stored(belongings: 'otra orden'));
      expect((await store.load('u1/w1', 'o1'))!.draft.belongings, 'b');
      expect((await store.load('u2/w2', 'o1'))!.draft.belongings, 'otro');
      expect((await store.load('u1/w1', 'o2'))!.draft.belongings, 'otra orden');
      expect(await store.load('u3/w3', 'o1'), isNull);
    },
  );

  test('delete elimina solo ese borrador', () async {
    await store.save('u1/w1', 'o1', stored());
    await store.save('u1/w1', 'o2', stored());
    await store.delete('u1/w1', 'o1');
    expect(await store.load('u1/w1', 'o1'), isNull);
    expect(await store.load('u1/w1', 'o2'), isNotNull);
  });

  test('un borrador corrupto se ignora en vez de romper', () async {
    await store.save('u1/w1', 'o1', stored());
    await db.customStatement(
      "UPDATE reception_drafts SET draft_json = 'no es json'",
    );
    expect(await store.load('u1/w1', 'o1'), isNull);
  });

  test('migración v1 → v2: conserva la cola de subidas y crea la tabla de borradores', () async {
    final raw = sqlite3.openInMemory();
    raw.execute('''
      CREATE TABLE upload_jobs (
        id TEXT NOT NULL PRIMARY KEY, identity TEXT NOT NULL, order_id TEXT NOT NULL,
        path TEXT NOT NULL, file_name TEXT NOT NULL, mime_type TEXT NOT NULL,
        size_bytes INTEGER NOT NULL, stage TEXT NOT NULL, visibility TEXT NOT NULL,
        created_at INTEGER NOT NULL, status TEXT NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0, url_attempt INTEGER NOT NULL DEFAULT 1,
        prepared INTEGER NOT NULL DEFAULT 0 CHECK (prepared IN (0, 1)),
        evidence_id TEXT NULL, error_code TEXT NULL, error_message TEXT NULL
      )''');
    raw.execute(
      "INSERT INTO upload_jobs (id, identity, order_id, path, file_name, mime_type, size_bytes, stage, visibility, created_at, status) VALUES ('j1','u1/w1','o1','/p','f.jpg','image/jpeg',10,'REPAIR','INTERNAL',1,'queued')",
    );
    raw.execute('PRAGMA user_version = 1');
    final old = AppDatabase(NativeDatabase.opened(raw));
    addTearDown(old.close);

    final jobs = await old.select(old.uploadJobs).get();
    expect(jobs.single.id, 'j1'); // lo de la v1 sigue ahí
    await DriftReceptionDraftStore(old).save('u1/w1', 'o1', stored());
    expect(await DriftReceptionDraftStore(old).load('u1/w1', 'o1'), isNotNull);
  });
}
