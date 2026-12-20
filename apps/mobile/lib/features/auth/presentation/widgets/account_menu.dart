import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../domain/entities/auth_entities.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../providers/biometric_controller.dart';

enum _Action { switchWorkshop, disableBiometric, logout }

/// Menú de la cuenta: quién es, cambiar de taller y cerrar sesión.
class AccountMenu extends ConsumerWidget {
  const AccountMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider);
    final biometricEnabled = ref.watch(
      biometricProvider.select((b) => b.enabled),
    );
    return PopupMenuButton<_Action>(
      tooltip: 'Cuenta',
      icon: const Icon(Icons.account_circle_outlined),
      onSelected: (a) => switch (a) {
        _Action.switchWorkshop => _switchWorkshop(context, ref),
        _Action.disableBiometric => _disableBiometric(context, ref),
        _Action.logout => _confirmLogout(context, ref),
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                me?.user.fullName ?? '',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text('${me?.workshop?.name ?? ''} · ${me?.role?.label ?? ''}'),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: _Action.switchWorkshop,
          child: Text('Cambiar de taller'),
        ),
        if (biometricEnabled)
          const PopupMenuItem(
            value: _Action.disableBiometric,
            child: Text('Desactivar acceso con huella'),
          ),
        const PopupMenuItem(
          value: _Action.logout,
          child: Text('Cerrar sesión'),
        ),
      ],
    );
  }

  Future<void> _switchWorkshop(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final manager = ref.read(sessionManagerProvider);
    final List<WorkshopChoice> workshops;
    try {
      workshops = await manager.myWorkshops();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(e))));
      return;
    }
    final currentId = ref.read(meProvider)?.workshop?.id;
    if (workshops.length < 2) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Solo tenés acceso a este taller.')),
      );
      return;
    }
    if (!context.mounted) return;
    final picked = await showModalBottomSheet<WorkshopChoice>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final w in workshops)
              ListTile(
                title: Text(w.workshopName),
                subtitle: Text(w.role.label),
                trailing: w.workshopId == currentId
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(context, w),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked.workshopId == currentId) return;
    try {
      await manager.switchWorkshop(picked.workshopId);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(authErrorMessage(e))));
    }
  }

  Future<void> _disableBiometric(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(biometricProvider.notifier).disable();
    messenger.showSnackBar(
      const SnackBar(content: Text('Acceso con huella desactivado.')),
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Querés cerrar sesión en este dispositivo?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    // Cerrar sesión a propósito también borra la huella guardada: el próximo ingreso es con clave.
    await ref.read(biometricProvider.notifier).disable();
    await ref.read(sessionManagerProvider).logout();
  }
}
