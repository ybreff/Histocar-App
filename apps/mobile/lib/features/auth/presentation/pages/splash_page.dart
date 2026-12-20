import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/ui/state_views.dart';
import '../../domain/entities/auth_state.dart';

/// Arranque: restaura la sesión. Si falla por red/servidor, ofrece reintentar sin perder la sesión.
class SplashPage extends ConsumerWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authStateProvider);
    return Scaffold(
      body: switch (state) {
        AuthRestoreFailed(:final error) => ErrorView(
          title: 'No pudimos abrir tu sesión',
          message: apiErrorMessage(error),
          onRetry: () => ref.read(sessionManagerProvider).restore(),
        ),
        _ => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/images/logo.png',
                height: 120,
                errorBuilder: (_, _, _) => const SizedBox(height: 120),
              ),
              const SizedBox(height: 24),
              const CircularProgressIndicator(),
            ],
          ),
        ),
      },
    );
  }
}
