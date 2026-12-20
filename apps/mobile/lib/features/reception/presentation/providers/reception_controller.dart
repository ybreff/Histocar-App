import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../domain/entities/reception_draft.dart';
import '../../domain/entities/reception_model.dart';
import '../../domain/entities/reception_results.dart';
import '../../domain/repositories/reception_repository.dart';

/// Recepción de una orden. `autoDispose`: se vuelve a pedir al reabrir la pantalla.
class ReceptionNotifier extends AsyncNotifier<Reception> {
  ReceptionNotifier(this.orderId);

  final String orderId;

  ReceptionRepository get _api => ref.read(receptionRepositoryProvider);

  @override
  Future<Reception> build() =>
      ref.watch(receptionRepositoryProvider).get(orderId);

  /// Vuelve a pedir la recepción conservando la anterior mientras carga.
  Future<void> reload() async {
    ref.invalidateSelf(asReload: true);
    try {
      await future;
    } catch (_) {
      // El error queda en el estado del provider.
    }
  }

  /// Guarda el borrador (`PUT`, `If-Match` = versión vigente; 0 la primera vez).
  Future<SaveResult> save(ReceptionDraft draft) async {
    final version = state.value?.version ?? 0;
    final result = await _api.save(orderId, version: version, draft: draft);
    state = AsyncData(result.reception);
    return result;
  }

  /// La firma se registró: el estado pasa a la recepción firmada que devolvió la API.
  void applySigned(Reception signed) => state = AsyncData(signed);
}

final receptionProvider = AsyncNotifierProvider.autoDispose
    .family<ReceptionNotifier, Reception, String>(ReceptionNotifier.new);
