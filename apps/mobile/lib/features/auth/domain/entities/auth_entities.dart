/// Roles de membresía (`contracts/src/enums/roles.ts`).
enum MembershipRole {
  owner('OWNER', 'Propietario'),
  admin('ADMIN', 'Administrador'),
  receptionist('RECEPTIONIST', 'Recepción'),
  technician('TECHNICIAN', 'Mecánico');

  const MembershipRole(this.wire, this.label);

  final String wire;
  final String label;

  static MembershipRole? tryParse(String? wire) {
    for (final r in values) {
      if (r.wire == wire) return r;
    }
    return null;
  }
}

class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.isPlatformAdmin,
    this.username,
    this.mustChangePassword = false,
    this.phone,
  });

  final String id;

  /// Nulo en los usuarios creados desde la app (entran con `usuario@taller`).
  final String? email;

  /// Usuario compuesto `usuario@taller`; nulo en las cuentas de email.
  final String? username;
  final String fullName;
  final bool isPlatformAdmin;

  /// La clave es temporal: hasta cambiarla la API solo deja ver `/auth/me` y cambiarla.
  final bool mustChangePassword;
  final String? phone;
}

class AuthWorkshop {
  const AuthWorkshop({
    required this.id,
    required this.name,
    required this.status,
  });

  final String id;
  final String name;
  final String status;
}

/// Taller al que el usuario puede entrar.
class WorkshopChoice {
  const WorkshopChoice({
    required this.membershipId,
    required this.workshopId,
    required this.workshopName,
    required this.workshopStatus,
    required this.role,
  });

  final String membershipId;
  final String workshopId;
  final String workshopName;
  final String workshopStatus;
  final MembershipRole role;
}

/// Sesión emitida (`SessionResponse`). `workshop`/`role` son null solo para admins de plataforma.
class SessionData {
  const SessionData({
    required this.accessToken,
    required this.user,
    required this.workshop,
    required this.role,
  });

  final String accessToken;
  final AuthUser user;
  final AuthWorkshop? workshop;
  final MembershipRole? role;
}

/// `GET /auth/me`: usuario, taller, rol y permisos del rol.
class MeData {
  const MeData({
    required this.user,
    required this.workshop,
    required this.role,
    required this.permissions,
    this.modules = const {},
  });

  final AuthUser user;
  final AuthWorkshop? workshop;
  final MembershipRole? role;
  final Set<String> permissions;

  /// Acceso del taller a cada módulo opcional (`INVENTORY`…): `FULL`, `READ_ONLY` o `NONE`.
  final Map<String, String> modules;

  bool can(String permission) => permissions.contains(permission);

  /// ¿El módulo está habilitado de verdad (se puede usar y crear)? Sin dato, no.
  bool moduleEnabled(String key) => modules[key] == 'FULL';
}

/// Sesión + credencial de refresh (el servidor la entrega en la cookie `__session`).
class SessionGrant {
  const SessionGrant({required this.session, required this.refreshToken});

  final SessionData session;
  final String refreshToken;
}

sealed class LoginResult {
  const LoginResult();
}

final class LoginSession extends LoginResult {
  const LoginSession(this.grant);

  final SessionGrant grant;
}

final class LoginWorkshopSelection extends LoginResult {
  const LoginWorkshopSelection({
    required this.selectionToken,
    required this.workshops,
  });

  final String selectionToken;
  final List<WorkshopChoice> workshops;
}

/// Segundo factor de administradores de plataforma. No soportado en la app de mecánicos.
final class LoginMfaRequired extends LoginResult {
  const LoginMfaRequired();
}
