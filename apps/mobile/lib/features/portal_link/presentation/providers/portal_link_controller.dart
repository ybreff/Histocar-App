import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../domain/entities/portal_link_entities.dart';

/// Estado del enlace de seguimiento de una orden.
class PortalLinkStatusNotifier extends AsyncNotifier<PortalLinkStatus> {
  PortalLinkStatusNotifier(this.orderId);

  final String orderId;

  @override
  Future<PortalLinkStatus> build() =>
      ref.watch(portalLinkRepositoryProvider).status(orderId);

  Future<void> reload() async {
    ref.invalidateSelf(asReload: true);
    try {
      await future;
    } catch (_) {
      // El error queda en el estado del provider.
    }
  }
}

final portalLinkStatusProvider = AsyncNotifierProvider.autoDispose
    .family<PortalLinkStatusNotifier, PortalLinkStatus, String>(
      PortalLinkStatusNotifier.new,
    );
