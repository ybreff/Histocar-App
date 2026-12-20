import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/storage/app_database.dart';

/// Se sobrescribe en `bootstrap` con la configuración del flavor.
final appConfigProvider = Provider<AppConfig>(
  (ref) => throw UnimplementedError(
    'appConfigProvider debe sobrescribirse en bootstrap',
  ),
);

/// Base local (cola de subidas). Una sola por proceso.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.open();
  ref.onDispose(db.close);
  return db;
});
