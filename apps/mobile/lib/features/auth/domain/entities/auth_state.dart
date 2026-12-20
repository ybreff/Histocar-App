import '../../../../core/error/api_exception.dart';
import 'auth_entities.dart';

enum SignOutReason { none, expired, loggedOut }

sealed class AuthState {
  const AuthState();
}

/// Arranque: todavía se intenta restaurar la sesión.
final class AuthUnknown extends AuthState {
  const AuthUnknown();
}

final class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated([this.reason = SignOutReason.none]);

  final SignOutReason reason;
}

/// Login válido en un usuario con varios talleres: falta elegir uno.
final class AuthSelectingWorkshop extends AuthState {
  const AuthSelectingWorkshop({
    required this.selectionToken,
    required this.workshops,
  });

  final String selectionToken;
  final List<WorkshopChoice> workshops;
}

/// No se pudo restaurar por un fallo transitorio (sin red, 5xx, 429). La credencial se conserva.
final class AuthRestoreFailed extends AuthState {
  const AuthRestoreFailed(this.error);

  final ApiException error;
}

final class AuthAuthenticated extends AuthState {
  const AuthAuthenticated({required this.session, required this.me});

  final SessionData session;
  final MeData me;

  MembershipRole? get role => me.role;
}
