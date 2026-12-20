import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../domain/entities/auth_state.dart';
import '../providers/biometric_controller.dart';

/// Tras un login escrito a mano, ya con la sesión abierta, ofrece activar el acceso con huella.
class BiometricEnrollmentListener extends ConsumerStatefulWidget {
  const BiometricEnrollmentListener({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<BiometricEnrollmentListener> createState() =>
      _BiometricEnrollmentListenerState();
}

class _BiometricEnrollmentListenerState
    extends ConsumerState<BiometricEnrollmentListener> {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(biometricProvider, (_, _) => _maybeAsk());
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAsk());
  }

  Future<void> _maybeAsk() async {
    final bio = ref.read(biometricProvider);
    final offer = bio.offer;
    if (_asking ||
        !mounted ||
        offer == null ||
        ref.read(authStateProvider) is! AuthAuthenticated) {
      return;
    }
    _asking = true;
    final controller = ref.read(biometricProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final accept = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Entrar con tu huella?'),
        content: const Text(
          'La próxima vez que tengas que ingresar, usá tu huella en lugar de escribir tu '
          'email y tu contraseña. Podés desactivarlo cuando quieras desde el menú de la cuenta.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Activar'),
          ),
        ],
      ),
    );
    if (accept == true) {
      final ok = await controller.enable(offer);
      if (!ok) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'No se activó el acceso con huella. Podés intentarlo en el próximo ingreso.',
            ),
          ),
        );
      }
    }
    controller.dismissOffer();
    _asking = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
