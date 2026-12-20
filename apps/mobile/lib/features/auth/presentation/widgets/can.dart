import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';

/// ¿El usuario autenticado tiene [permission]?
final canProvider = Provider.family<bool, String>((ref, permission) {
  final me = ref.watch(meProvider);
  return me?.can(permission) ?? false;
});

/// Muestra [child] solo si el usuario tiene [permission].
class Can extends ConsumerWidget {
  const Can(this.permission, {required this.child, this.fallback, super.key});

  final String permission;
  final Widget child;
  final Widget? fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(canProvider(permission))
        ? child
        : (fallback ?? const SizedBox.shrink());
  }
}
