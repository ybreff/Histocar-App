import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../orders/presentation/providers/order_detail_controller.dart';
import '../../domain/entities/estimate_entities.dart';

/// Versiones del presupuesto de una orden, la más nueva primero.
final estimateVersionsProvider = FutureProvider.autoDispose
    .family<List<EstimateSummary>, String>(
      (ref, orderId) => ref.watch(estimatesRepositoryProvider).list(orderId),
    );

typedef EstimateKey = ({String orderId, String id});

/// Un presupuesto y sus acciones. Tras cada escritura el estado queda con la respuesta del
/// servidor; enviar y registrar la respuesta del cliente también refrescan la orden (puede pasar a
/// "Esperando aprobación" o recibir los trabajos aprobados).
class EstimateDetailNotifier extends AsyncNotifier<Estimate> {
  EstimateDetailNotifier(this.key);

  final EstimateKey key;

  @override
  Future<Estimate> build() =>
      ref.watch(estimatesRepositoryProvider).get(key.id);

  Future<void> reload() async {
    ref.invalidateSelf(asReload: true);
    ref.invalidate(estimateVersionsProvider(key.orderId));
    try {
      await future;
    } catch (_) {
      // El error queda en el estado del provider.
    }
  }

  int get _rowVersion => state.requireValue.rowVersion;

  Future<void> save(Map<String, Object?> body) async {
    final updated = await ref
        .read(estimatesRepositoryProvider)
        .update(key.id, rowVersion: _rowVersion, body: body);
    state = AsyncData(updated);
    ref.invalidate(estimateVersionsProvider(key.orderId));
  }

  Future<SendResult> send() async {
    final result = await ref
        .read(estimatesRepositoryProvider)
        .send(key.id, rowVersion: _rowVersion);
    state = AsyncData(result.estimate);
    ref.invalidate(estimateVersionsProvider(key.orderId));
    await ref.read(orderDetailProvider(key.orderId).notifier).reload();
    return result;
  }

  Future<void> discard() async {
    await ref
        .read(estimatesRepositoryProvider)
        .delete(key.id, rowVersion: _rowVersion);
    ref.invalidate(estimateVersionsProvider(key.orderId));
  }

  Future<DecideResult> decide({
    required bool approved,
    required DecisionChannel channel,
    required String name,
    required String idempotencyKey,
    String? reason,
  }) async {
    final result = await ref
        .read(estimatesRepositoryProvider)
        .decide(
          key.id,
          approved: approved,
          channel: channel,
          decidedByName: name,
          reason: reason,
          idempotencyKey: idempotencyKey,
        );
    state = AsyncData(result.estimate);
    ref.invalidate(estimateVersionsProvider(key.orderId));
    await ref.read(orderDetailProvider(key.orderId).notifier).reload();
    return result;
  }
}

final estimateDetailProvider = AsyncNotifierProvider.autoDispose
    .family<EstimateDetailNotifier, Estimate, EstimateKey>(
      EstimateDetailNotifier.new,
    );
