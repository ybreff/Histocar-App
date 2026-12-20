import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/repositories/auth_repository_impl.dart';
import '../../features/auth/data/interceptors/auth_interceptor.dart';
import '../../features/auth/domain/entities/auth_entities.dart';
import '../../features/auth/data/datasources/refresh_token_stores.dart';
import '../../features/auth/data/datasources/local_auth_biometric_authenticator.dart';
import '../../features/auth/data/datasources/saved_login_stores.dart';
import '../../features/auth/domain/repositories/biometric_authenticator.dart';
import '../../features/auth/domain/repositories/saved_login_store.dart';
import '../../features/auth/domain/usecases/biometric_access.dart';
import '../../features/auth/domain/usecases/session_manager.dart';
import '../../core/network/api_client.dart';
import '../../features/auth/domain/entities/auth_state.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/domain/repositories/refresh_token_store.dart';
import 'core_providers.dart';

final refreshTokenStoreProvider = Provider<RefreshTokenStore>(
  (ref) => SecureRefreshTokenStore(),
);

final biometricAuthenticatorProvider = Provider<BiometricAuthenticator>(
  (ref) => LocalAuthBiometricAuthenticator(),
);

final savedLoginStoreProvider = Provider<SavedLoginStore>(
  (ref) => SecureSavedLoginStore(),
);

final biometricAccessProvider = Provider<BiometricAccess>(
  (ref) => BiometricAccess(
    authenticator: ref.watch(biometricAuthenticatorProvider),
    store: ref.watch(savedLoginStoreProvider),
  ),
);

/// `Dio` SIN interceptor de auth: lo usan las llamadas de autenticación (evita bucles de refresh).
final authDioProvider = Provider<Dio>(
  (ref) => createDio(ref.watch(appConfigProvider)),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => DioAuthRepository(ref.watch(authDioProvider)),
);

final sessionManagerProvider = Provider<SessionManager>((ref) {
  final manager = SessionManager(
    api: ref.watch(authRepositoryProvider),
    store: ref.watch(refreshTokenStoreProvider),
  );
  ref.onDispose(manager.dispose);
  return manager;
});

/// Espejo reactivo del estado de sesión para los widgets.
class AuthStateNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    final notifier = ref.watch(sessionManagerProvider).state;
    void sync() => state = notifier.value;
    notifier.addListener(sync);
    ref.onDispose(() => notifier.removeListener(sync));
    return notifier.value;
  }
}

final authStateProvider = NotifierProvider<AuthStateNotifier, AuthState>(
  AuthStateNotifier.new,
);

/// Usuario, rol y permisos de la sesión actual (null si no hay sesión).
final meProvider = Provider<MeData?>((ref) {
  final s = ref.watch(authStateProvider);
  return s is AuthAuthenticated ? s.me : null;
});

/// `Dio` autenticado: Bearer + refresh ante 401. Para todo lo que no sea autenticación.
final apiDioProvider = Provider<Dio>((ref) {
  final session = ref.watch(sessionManagerProvider);
  return createDio(
    ref.watch(appConfigProvider),
    interceptors: (dio) => [AuthInterceptor(session: session, dio: dio)],
  );
});

/// Exposición para pruebas: un [ValueListenable] del estado de sesión (router).
ValueListenable<AuthState> sessionListenable(Ref ref) =>
    ref.read(sessionManagerProvider).state;

/// Identidad de la sesión (`usuario/taller`). Los estados con datos del usuario la observan para
/// reiniciarse al cambiar de usuario o de taller.
final sessionIdentityProvider = Provider<String?>((ref) {
  final me = ref.watch(meProvider);
  if (me == null) return null;
  return '${me.user.id}/${me.workshop?.id}';
});
