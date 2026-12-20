import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Cola de subidas de evidencias. NO se guarda la URL firmada (es una credencial de escritura de
/// 10 minutos): al reanudar se confirma la evidencia o se pide otra URL.
@DataClassName('UploadJobRow')
class UploadJobs extends Table {
  TextColumn get id => text()();
  TextColumn get identity => text()();
  TextColumn get orderId => text()();
  TextColumn get path => text()();
  TextColumn get fileName => text()();
  TextColumn get mimeType => text()();
  IntColumn get sizeBytes => integer()();
  TextColumn get stage => text()();
  TextColumn get visibility => text()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get status => text()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  IntColumn get urlAttempt => integer().withDefault(const Constant(1))();
  BoolColumn get prepared => boolean().withDefault(const Constant(false))();
  TextColumn get evidenceId => text().nullable()();
  TextColumn get errorCode => text().nullable()();
  TextColumn get errorMessage => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Borrador local de la recepción (autoguardado mientras se edita, sin enviar al servidor).
@DataClassName('ReceptionDraftRow')
class ReceptionDrafts extends Table {
  TextColumn get identity => text()();
  TextColumn get orderId => text()();
  TextColumn get draftJson => text()();
  TextColumn get baselineJson => text()();
  IntColumn get baseVersion => integer()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {identity, orderId};
}

@DriftDatabase(tables: [UploadJobs, ReceptionDrafts])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Base real del dispositivo (`gestiontm.sqlite`).
  factory AppDatabase.open() => AppDatabase(driftDatabase(name: 'gestiontm'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // v2: borradores locales de la recepción.
      if (from < 2) await m.createTable(receptionDrafts);
    },
  );
}
