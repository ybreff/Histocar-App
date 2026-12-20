import 'app/bootstrap.dart';
import 'core/config/app_config.dart';

/// Entrada por defecto (`flutter run`): flavor dev. Ver `main_dev/staging/prod.dart`.
Future<void> main() => bootstrap(Flavor.dev);
