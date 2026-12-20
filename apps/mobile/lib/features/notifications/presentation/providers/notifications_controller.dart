import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../core/error/api_exception.dart';
import '../../domain/entities/notification_entities.dart';
import '../../domain/repositories/notifications_repository.dart';

/// Cantidad de avisos sin leer (insignia de la barra inferior). Consulta cada
/// `NOTIFICATIONS_POLL_SECONDS` (60 s por defecto) mientras hay sesión (no hay push todavía: B3).
class UnreadCountNotifier extends Notifier<int> {
  Timer? _timer;

  @override
  int build() {
    final identity = ref.watch(sessionIdentityProvider);
    ref.onDispose(() => _timer?.cancel());
    if (identity == null) return 0;
    Future.microtask(refresh);
    _timer = Timer.periodic(
      ref.read(appConfigProvider).notificationsPollInterval,
      (_) => refresh(),
    );
    return 0;
  }

  Future<void> refresh() async {
    try {
      final page = await ref
          .read(notificationsRepositoryProvider)
          .list(unreadOnly: true, limit: 1);
      state = page.unreadCount;
    } catch (_) {
      // Sin red o sin permiso: se conserva el último valor.
    }
  }

  void set(int count) => state = count < 0 ? 0 : count;
}

final unreadCountProvider = NotifierProvider<UnreadCountNotifier, int>(
  UnreadCountNotifier.new,
);

class NotificationsState {
  const NotificationsState({
    this.unreadOnly = false,
    this.items = const [],
    this.nextCursor,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.error,
  });

  final bool unreadOnly;
  final List<AppNotification> items;
  final String? nextCursor;
  final bool isLoading;
  final bool isLoadingMore;
  final ApiException? error;

  bool get hasMore => nextCursor != null;

  NotificationsState copyWith({
    bool? unreadOnly,
    List<AppNotification>? items,
    String? Function()? nextCursor,
    bool? isLoading,
    bool? isLoadingMore,
    ApiException? Function()? error,
  }) => NotificationsState(
    unreadOnly: unreadOnly ?? this.unreadOnly,
    items: items ?? this.items,
    nextCursor: nextCursor != null ? nextCursor() : this.nextCursor,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    error: error != null ? error() : this.error,
  );
}

class NotificationsController extends Notifier<NotificationsState> {
  int _generation = 0;

  NotificationsRepository get _repo =>
      ref.read(notificationsRepositoryProvider);

  @override
  NotificationsState build() {
    ref.watch(sessionIdentityProvider);
    Future.microtask(refresh);
    return const NotificationsState();
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    state = state.copyWith(isLoading: true, error: () => null);
    try {
      final page = await _repo.list(unreadOnly: state.unreadOnly);
      if (generation != _generation) return;
      state = state.copyWith(
        items: page.items,
        nextCursor: () => page.nextCursor,
        isLoading: false,
      );
      ref.read(unreadCountProvider.notifier).set(page.unreadCount);
    } catch (e) {
      if (generation != _generation) return;
      state = state.copyWith(isLoading: false, error: () => asApiException(e));
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    final generation = _generation;
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await _repo.list(
        unreadOnly: state.unreadOnly,
        cursor: state.nextCursor,
      );
      if (generation != _generation) return;
      state = state.copyWith(
        items: [...state.items, ...page.items],
        nextCursor: () => page.nextCursor,
        isLoadingMore: false,
      );
    } catch (_) {
      if (generation != _generation) return;
      state = state.copyWith(isLoadingMore: false);
    }
  }

  void setUnreadOnly(bool value) {
    if (value == state.unreadOnly) return;
    state = state.copyWith(unreadOnly: value);
    refresh();
  }

  /// Marca una como leída (optimista; si la API falla vuelve atrás).
  Future<void> markRead(AppNotification n) async {
    if (!n.isUnread) return;
    final before = state.items;
    final now = DateTime.now().toUtc().toIso8601String();
    state = state.copyWith(
      items: [for (final i in before) i.id == n.id ? i.asRead(now) : i],
    );
    ref
        .read(unreadCountProvider.notifier)
        .set(ref.read(unreadCountProvider) - 1);
    try {
      await _repo.markRead(n.id);
    } catch (_) {
      state = state.copyWith(items: before);
      ref.read(unreadCountProvider.notifier).refresh();
    }
  }

  Future<void> markAllRead() async {
    final before = state.items;
    final now = DateTime.now().toUtc().toIso8601String();
    state = state.copyWith(items: [for (final i in before) i.asRead(now)]);
    ref.read(unreadCountProvider.notifier).set(0);
    try {
      await _repo.markAllRead();
      if (state.unreadOnly) await refresh();
    } catch (_) {
      state = state.copyWith(items: before);
      ref.read(unreadCountProvider.notifier).refresh();
      rethrow;
    }
  }
}

final notificationsControllerProvider =
    NotifierProvider<NotificationsController, NotificationsState>(
      NotificationsController.new,
    );
