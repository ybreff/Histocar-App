import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/error/api_exception.dart';
import '../entities/auth_entities.dart';
import '../entities/auth_state.dart';
import '../repositories/auth_repository.dart';
import '../repositories/refresh_token_store.dart';

enum RefreshOutcome { ok, expired, transient }

/// Sesión del usuario (equivalente a `session-manager.ts` del panel web).
///
/// - Access token solo en memoria; credencial de refresh en [RefreshTokenStore].
/// - Refresh *single-flight*: 401 concurrentes comparten una sola llamada.
/// - `REFRESH_RACE` se reintenta una vez tras [raceRetryDelay].
/// - Sin red, 5xx o 429 en el refresh NO cierra la sesión; 401/403 sí.
class SessionManager {
  SessionManager({
    required this._api,
    required this._store,
    this.raceRetryDelay = const Duration(milliseconds: 400),
  });

  final AuthRepository _api;
  final RefreshTokenStore _store;
  final Duration raceRetryDelay;

  final ValueNotifier<AuthState> state = ValueNotifier(const AuthUnknown());

  String? _accessToken;
  Future<RefreshOutcome>? _inflightRefresh;

  /// Token vigente para el header `Authorization`.
  String? get accessToken => _accessToken;

  /// Al arrancar la app: intenta recuperar la sesión con la credencial guardada.
  Future<void> restore() async {
    final token = await _store.read();
    if (token == null || token.isEmpty) {
      state.value = const AuthUnauthenticated();
      return;
    }
    final outcome = await refreshAccessToken();
    if (outcome == RefreshOutcome.expired) {
      return; // ya quedó en AuthUnauthenticated(expired)
    }
    if (outcome == RefreshOutcome.transient) {
      if (state.value is! AuthRestoreFailed) {
        state.value = const AuthRestoreFailed(ApiException.network());
      }
    }
  }

  /// Devuelve el resultado del login. Para [LoginSession] y selección ya actualiza el estado.
  Future<LoginResult> login(String identifier, String password) async {
    final result = await _api.login(identifier.trim(), password);
    switch (result) {
      case LoginSession(:final grant):
        await _establish(grant);
      case LoginWorkshopSelection(:final selectionToken, :final workshops):
        state.value = AuthSelectingWorkshop(
          selectionToken: selectionToken,
          workshops: workshops,
        );
      case LoginMfaRequired():
        break;
    }
    return result;
  }

  Future<void> selectWorkshop(String workshopId) async {
    final current = state.value;
    if (current is! AuthSelectingWorkshop) return;
    final grant = await _api.selectWorkshop(current.selectionToken, workshopId);
    await _establish(grant);
  }

  /// Cambia de taller con la sesión abierta (rota la credencial de refresh).
  Future<void> switchWorkshop(String workshopId) async {
    final access = _accessToken;
    final refresh = await _store.read();
    if (access == null || refresh == null) return;
    final grant = await _api.switchWorkshop(
      workshopId: workshopId,
      accessToken: access,
      refreshToken: refresh,
    );
    await _establish(grant);
  }

  Future<List<WorkshopChoice>> myWorkshops() async {
    final access = _accessToken;
    if (access == null) return const [];
    return _api.workshops(access);
  }

  /// Cierra sesión. Mejor esfuerzo contra el servidor; siempre limpia lo local.
  Future<void> logout() async {
    final refresh = await _store.read();
    if (refresh != null) {
      try {
        await _api.logout(refresh);
      } catch (_) {
        // Sin red: igualmente se descarta la credencial local.
      }
    }
    await _clear(SignOutReason.loggedOut);
  }

  /// Renueva el access token. *Single-flight*.
  Future<RefreshOutcome> refreshAccessToken() =>
      _inflightRefresh ??= _doRefresh().whenComplete(() {
        _inflightRefresh = null;
      });

  Future<RefreshOutcome> _doRefresh() async {
    var attempt = 0;
    while (true) {
      final token = await _store.read();
      if (token == null || token.isEmpty) {
        await _clear(SignOutReason.expired);
        return RefreshOutcome.expired;
      }
      try {
        final grant = await _api.refresh(token);
        await _establish(grant);
        return RefreshOutcome.ok;
      } on ApiException catch (e) {
        if (e.code == 'REFRESH_RACE' && attempt == 0) {
          attempt++;
          await Future<void>.delayed(raceRetryDelay);
          continue;
        }
        if (e.status == 401 || e.status == 403) {
          await _clear(SignOutReason.expired);
          return RefreshOutcome.expired;
        }
        if (state.value is! AuthAuthenticated) {
          state.value = AuthRestoreFailed(e);
        }
        return RefreshOutcome.transient;
      } catch (e) {
        final api = asApiException(e);
        if (state.value is! AuthAuthenticated) {
          state.value = AuthRestoreFailed(api);
        }
        return RefreshOutcome.transient;
      }
    }
  }

  Future<void> _establish(SessionGrant grant) async {
    await _store.write(grant.refreshToken);
    _accessToken = grant.session.accessToken;
    final MeData me;
    try {
      me = await _api.me(grant.session.accessToken);
    } on ApiException {
      // La credencial ya rotó y quedó guardada; si /me falla se reintenta al reabrir.
      state.value = const AuthRestoreFailed(ApiException.network());
      rethrow;
    }
    state.value = AuthAuthenticated(session: grant.session, me: me);
  }

  Future<void> _clear(SignOutReason reason) async {
    _accessToken = null;
    await _store.clear();
    state.value = AuthUnauthenticated(reason);
  }

  void dispose() => state.dispose();
}
