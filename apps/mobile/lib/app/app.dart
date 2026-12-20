import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/ui/theme.dart';
import '../features/auth/presentation/providers/biometric_controller.dart';
import '../features/auth/presentation/widgets/app_lock_gate.dart';
import 'providers.dart';
import 'router.dart';

class GestionTmApp extends ConsumerStatefulWidget {
  const GestionTmApp({super.key});

  @override
  ConsumerState<GestionTmApp> createState() => _GestionTmAppState();
}

class _GestionTmAppState extends ConsumerState<GestionTmApp> {
  @override
  void initState() {
    super.initState();
    // Restaura la sesión guardada (si hay) al abrir la app.
    Future.microtask(() => ref.read(sessionManagerProvider).restore());
    // Acceso con huella: ¿lo soporta el teléfono y está activado? Define si se bloquea la app.
    Future.microtask(() => ref.read(biometricProvider.notifier).load());
    // Retoma las subidas pendientes del usuario cuando hay sesión (al abrir la app o al ingresar).
    ref.listenManual(sessionIdentityProvider, (previous, identity) {
      if (identity != null) ref.read(uploadEngineProvider).resume();
    }, fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'HistoCar',
      debugShowCheckedModeBanner: false,
      theme: buildLightTheme(),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) =>
          AppLockGate(child: child ?? const SizedBox()),
      locale: const Locale('es', 'UY'),
      supportedLocales: const [Locale('es', 'UY'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}
