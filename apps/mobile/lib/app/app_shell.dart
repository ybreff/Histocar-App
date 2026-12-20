import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/presentation/widgets/biometric_enrollment_listener.dart';
import '../features/auth/presentation/widgets/can.dart';
import '../core/ui/theme.dart';
import '../features/notifications/presentation/providers/notifications_controller.dart';
import 'router.dart';
import '../features/auth/domain/entities/permissions.dart';

/// Barra inferior oscura con botón central "Nueva orden": Órdenes · Buscar · [+] · Avisos (con
/// insignia de no leídos) · Resumen. Cada pestaña conserva su estado al cambiar.
class AppShell extends ConsumerWidget {
  const AppShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider);
    final canCreate = ref.watch(canProvider(Perm.workOrdersCreate));

    Widget item(int i, IconData icon, IconData selectedIcon, String label) {
      final selected = shell.currentIndex == i;
      return Expanded(
        child: InkWell(
          // Tocar la pestaña activa vuelve a su raíz.
          onTap: () =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Badge(
                  isLabelVisible: i == 2 && unread > 0,
                  label: Text(unread > 99 ? '99+' : '$unread'),
                  child: Icon(
                    selected ? selectedIcon : icon,
                    color: selected ? Colors.white : const Color(0x99FFFFFF),
                    size: 26,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? Colors.white : const Color(0x99FFFFFF),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: BiometricEnrollmentListener(child: shell),
      extendBody: false,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: canCreate
          ? SizedBox(
              width: 64,
              height: 64,
              child: FloatingActionButton(
                tooltip: 'Nueva orden',
                shape: const CircleBorder(),
                onPressed: () => context.push(AppRoutes.newOrder),
                child: const Icon(Icons.add, size: 32),
              ),
            )
          : null,
      bottomNavigationBar: BottomAppBar(
        color: AppColors.primary,
        padding: EdgeInsets.zero,
        height: 68,
        shape: canCreate ? const CircularNotchedRectangle() : null,
        notchMargin: 8,
        child: Row(
          children: [
            item(0, Icons.assignment_outlined, Icons.assignment, 'Órdenes'),
            item(1, Icons.search, Icons.search, 'Buscar'),
            if (canCreate) const SizedBox(width: 72),
            item(
              2,
              Icons.notifications_outlined,
              Icons.notifications,
              'Avisos',
            ),
            item(3, Icons.dashboard_outlined, Icons.dashboard, 'Resumen'),
          ],
        ),
      ),
    );
  }
}
