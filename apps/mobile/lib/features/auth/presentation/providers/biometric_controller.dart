import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../core/error/api_exception.dart';
import '../../domain/entities/auth_entities.dart';
import '../../domain/repositories/biometric_authenticator.dart';
import '../../domain/repositories/saved_login_store.dart';

class BiometricState {
  const BiometricState({
    this.loaded = false,
    this.supported = false,
    this.enabled = false,
    this.locked = true,
    this.offer,
  });

  /// Ya se sabe si el teléfono lo soporta y si hay credenciales guardadas.
  final bool loaded;

  /// El teléfono tiene huella/rostro o bloqueo de pantalla registrado.
  final bool supported;

  /// La persona activó el acceso con huella (hay credenciales guardadas).
  final bool enabled;

  /// La app está bloqueada: al abrirla con el acceso activado se pide la huella.
  final bool locked;

  /// Credenciales recién escritas a mano: se ofrece activar el acceso con huella.
  final SavedLogin? offer;

  BiometricState copyWith({
    bool? loaded,
    bool? supported,
    bool? enabled,
    bool? locked,
    SavedLogin? offer,
    bool clearOffer = false,
  }) => BiometricState(
    loaded: loaded ?? this.loaded,
    supported: supported ?? this.supported,
    enabled: enabled ?? this.enabled,
    locked: locked ?? this.locked,
    offer: clearOffer ? null : (offer ?? this.offer),
  );
}

enum BiometricSignIn {
  /// Entró con las credenciales guardadas.
  success,

  /// No confirmó la huella o no hay credenciales guardadas.
  cancelled,

  /// El servidor rechazó las credenciales guardadas (cambió la contraseña): se borraron.
  invalidated,

  /// La cuenta pide verificación en dos pasos, que la app no soporta.
  mfaRequired,
}

/// Acceso con huella: bloqueo al abrir la app, entrada sin escribir y activación opcional.
class BiometricController extends Notifier<BiometricState> {
  @override
  BiometricState build() => const BiometricState();

  /// Al abrir la app: ¿el teléfono lo soporta y hay credenciales guardadas?
  Future<void> load() async {
    final access = ref.read(biometricAccessProvider);
    final supported = await access.isSupported();
    var saved = supported && await access.hasSavedLogin();
    if (!supported) {
      // Sin bloqueo de pantalla ya no hay con qué proteger las credenciales: se descartan.
      await access.forget();
      saved = false;
    }
    state = state.copyWith(
      loaded: true,
      supported: supported,
      enabled: saved,
      locked: saved,
    );
  }

  /// Pide la huella para desbloquear la app. `true` si quedó desbloqueada.
  Future<bool> unlock() async {
    final result = await ref.read(biometricAccessProvider).unlock();
    if (result == BiometricResult.success) {
      state = state.copyWith(locked: false);
      return true;
    }
    return false;
  }

  /// La persona acaba de entrar con su clave (o con la huella): no hace falta volver a pedirla.
  void markUnlocked() => state = state.copyWith(locked: false);

  /// Ofrece activar el acceso con huella tras un login escrito a mano.
  void offerEnrollment(SavedLogin login) {
    if (state.supported && !state.enabled) {
      state = state.copyWith(offer: login);
    }
  }

  void dismissOffer() => state = state.copyWith(clearOffer: true);

  /// Confirma la huella y guarda las credenciales. `false` si no se confirmó.
  Future<bool> enable(SavedLogin login) async {
    final ok = await ref.read(biometricAccessProvider).enable(login);
    if (ok) {
      state = state.copyWith(enabled: true, locked: false, clearOffer: true);
    }
    return ok;
  }

  /// Borra las credenciales guardadas (desactivar o cerrar sesión a propósito).
  Future<void> disable() async {
    await ref.read(biometricAccessProvider).forget();
    state = state.copyWith(enabled: false, locked: false, clearOffer: true);
  }

  /// Entra con las credenciales guardadas, tras confirmar la huella.
  Future<BiometricSignIn> signIn() async {
    final saved = await ref
        .read(biometricAccessProvider)
        .readAfterAuthentication();
    if (saved == null) return BiometricSignIn.cancelled;
    try {
      final result = await ref
          .read(sessionManagerProvider)
          .login(saved.identifier, saved.password);
      if (result is LoginMfaRequired) return BiometricSignIn.mfaRequired;
      markUnlocked();
      return BiometricSignIn.success;
    } on ApiException catch (e) {
      if (e.code == 'INVALID_CREDENTIALS') {
        await disable();
        return BiometricSignIn.invalidated;
      }
      rethrow;
    }
  }
}

final biometricProvider = NotifierProvider<BiometricController, BiometricState>(
  BiometricController.new,
);
