import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/ui/theme.dart';
import '../../domain/entities/auth_state.dart';
import '../providers/biometric_controller.dart';

/// Tapa la app con una pantalla de bloqueo mientras haya sesión y el acceso con huella esté activado
/// y sin confirmar. El contenido queda debajo (sin tocar ni leer) para conservar su estado.
class AppLockGate extends ConsumerWidget {
  const AppLockGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bio = ref.watch(biometricProvider);
    final auth = ref.watch(authStateProvider);
    final locked = auth is AuthAuthenticated && (!bio.loaded || bio.locked);
    return Stack(
      children: [
        IgnorePointer(
          ignoring: locked,
          child: ExcludeSemantics(excluding: locked, child: child),
        ),
        if (locked)
          Positioned.fill(
            // Sin cargar todavía no se sabe si hay que pedir la huella: solo se tapa.
            child: bio.loaded ? const LockScreen() : const _Cover(),
          ),
      ],
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Pide la huella apenas aparece la pantalla.
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(biometricProvider.notifier).unlock();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    await ref.read(biometricProvider.notifier).disable();
    await ref.read(sessionManagerProvider).logout();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lock_outline,
                  size: 56,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  'HistoCar está bloqueada',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Confirmá con tu huella para seguir.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _busy ? null : _unlock,
                  icon: const Icon(Icons.fingerprint),
                  label: const Text('Desbloquear'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _busy ? null : _logout,
                  child: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
