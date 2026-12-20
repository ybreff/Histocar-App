import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../domain/entities/evidence_entities.dart';
import '../../domain/repositories/evidence_repository.dart';

/// Evidencias (fotos y PDF) de una orden, con refresco automático:
///  - cada 3 s mientras alguna esté `PROCESSING` (el worker genera la miniatura);
///  - cada 8 min si no (las URL firmadas de lectura duran 10 min);
///  - al terminar una subida de esta orden.
/// `autoDispose`: al salir de la pantalla se cancelan los temporizadores.
class EvidenceListNotifier extends AsyncNotifier<List<EvidenceItem>> {
  EvidenceListNotifier(this.orderId);

  final String orderId;
  Timer? _timer;

  EvidenceRepository get _api => ref.read(evidenceRepositoryProvider);

  @override
  Future<List<EvidenceItem>> build() async {
    final sub = ref
        .watch(uploadEngineProvider)
        .completed
        .where((e) => e.orderId == orderId)
        .listen((_) => refresh());
    ref.onDispose(() {
      sub.cancel();
      _timer?.cancel();
    });
    final items = await ref.watch(evidenceRepositoryProvider).list(orderId);
    _schedule(items);
    return items;
  }

  void _schedule(List<EvidenceItem> items) {
    _timer?.cancel();
    final delay = items.any((i) => i.isProcessing)
        ? const Duration(seconds: 3)
        : const Duration(minutes: 8);
    _timer = Timer(delay, refresh);
  }

  /// Vuelve a pedir la lista sin mostrar "cargando". Si falla y ya había datos, los conserva.
  Future<void> refresh() async {
    try {
      final items = await _api.list(orderId);
      state = AsyncData(items);
      _schedule(items);
    } catch (e, st) {
      if (state.hasValue) {
        _timer?.cancel();
        _timer = Timer(const Duration(seconds: 30), refresh);
      } else {
        state = AsyncError(e, st);
      }
    }
  }

  List<EvidenceItem> get _current => state.value ?? const [];

  void _replace(
    Iterable<String> ids,
    EvidenceItem Function(EvidenceItem) change,
  ) {
    final set = ids.toSet();
    state = AsyncData([
      for (final i in _current) set.contains(i.id) ? change(i) : i,
    ]);
  }

  /// Cambia la visibilidad de una evidencia (optimista; vuelve atrás si la API falla).
  Future<void> setVisibility(String id, EvidenceVisibility visibility) async {
    final before = _current;
    _replace([id], (i) => i.copyWith(visibility: visibility));
    try {
      await _api.update(id, visibility: visibility);
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
  }

  /// Cambia la visibilidad de varias a la vez (1–100). Los PDF se omiten (siempre internos).
  /// Devuelve cuántas se cambiaron.
  Future<int> bulkVisibility(
    List<String> ids,
    EvidenceVisibility visibility,
  ) async {
    final eligible = [
      for (final i in _current)
        if (ids.contains(i.id) && !i.isPdf) i.id,
    ];
    if (eligible.isEmpty) return 0;
    final before = _current;
    _replace(eligible, (i) => i.copyWith(visibility: visibility));
    try {
      for (var start = 0; start < eligible.length; start += 100) {
        final end = start + 100 > eligible.length
            ? eligible.length
            : start + 100;
        await _api.bulkVisibility(
          orderId,
          eligible.sublist(start, end),
          visibility,
        );
      }
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
    return eligible.length;
  }

  /// Texto vacío = quitar la descripción.
  Future<void> setCaption(String id, String text) async {
    final t = text.trim();
    await _api.update(
      id,
      caption: t.isEmpty ? null : t,
      clearCaption: t.isEmpty,
    );
    _replace([id], (i) => i.copyWith(caption: () => t.isEmpty ? null : t));
  }

  Future<void> delete(String id) async {
    await _api.delete(id);
    state = AsyncData([
      for (final i in _current)
        if (i.id != id) i,
    ]);
  }
}

final evidenceListProvider = AsyncNotifierProvider.autoDispose
    .family<EvidenceListNotifier, List<EvidenceItem>, String>(
      EvidenceListNotifier.new,
    );

/// Lo que se recuerda por orden para la próxima foto: etapa elegida (si el usuario eligió una) y
/// visibilidad. Sin elección, la etapa sigue al estado de la orden.
class CaptureDraft {
  const CaptureDraft({
    this.stage,
    this.visibility = EvidenceVisibility.internal,
  });

  final EvidenceStage? stage;
  final EvidenceVisibility visibility;
}

class CaptureDraftNotifier extends Notifier<CaptureDraft> {
  CaptureDraftNotifier(this.orderId);

  final String orderId;

  @override
  CaptureDraft build() {
    // Se reinicia al cambiar de usuario o de taller.
    ref.watch(sessionIdentityProvider);
    return const CaptureDraft();
  }

  void setStage(EvidenceStage stage) =>
      state = CaptureDraft(stage: stage, visibility: state.visibility);

  void setVisibility(EvidenceVisibility v) =>
      state = CaptureDraft(stage: state.stage, visibility: v);
}

final captureDraftProvider =
    NotifierProvider.family<CaptureDraftNotifier, CaptureDraft, String>(
      CaptureDraftNotifier.new,
    );
