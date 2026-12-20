import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config/app_config.dart';
import 'app.dart';
import 'providers.dart';

Future<void> bootstrap(Flavor flavor) async {
  WidgetsFlutterBinding.ensureInitialized();
  final AppConfig config;
  try {
    config = AppConfig.forFlavor(flavor);
    // Un build de release con la URL de ejemplo (`*.invalid`) nunca podría hablar con la API.
    if (kReleaseMode && config.usesPlaceholderUrl) {
      throw const ConfigException(
        'API_BASE_URL no está configurada. Compilar con '
        '--dart-define-from-file=env/<flavor>.json o --dart-define=API_BASE_URL=...',
      );
    }
  } on ConfigException catch (e) {
    runApp(ConfigErrorApp(message: e.message));
    return;
  }
  runApp(
    ProviderScope(
      // Los errores de red se muestran con 'Reintentar'; Riverpod 3 no debe reintentar solo.
      retry: (retryCount, error) => null,
      overrides: [appConfigProvider.overrideWithValue(config)],
      child: const GestionTmApp(),
    ),
  );
}

/// Pantalla mínima cuando la configuración del build es inválida.
class ConfigErrorApp extends StatelessWidget {
  const ConfigErrorApp({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HistoCar',
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                'Configuración inválida\n\n$message',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
