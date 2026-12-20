import '../repositories/biometric_authenticator.dart';
import '../repositories/saved_login_store.dart';

/// Acceso con huella: confirma la identidad con el teléfono antes de usar o guardar las credenciales.
///
/// - Las credenciales solo se leen DESPUÉS de una autenticación exitosa.
/// - Se guardan al activar (tras confirmar con la huella) y se borran al desactivar, al cerrar
///   sesión a propósito o si el servidor las rechaza (cambió la contraseña).
class BiometricAccess {
  BiometricAccess({required this._authenticator, required this._store});

  final BiometricAuthenticator _authenticator;
  final SavedLoginStore _store;

  static const _unlockReason = 'Confirmá que sos vos para entrar a HistoCar';
  static const _enableReason =
      'Confirmá tu huella para activar el acceso rápido';

  Future<bool> isSupported() => _authenticator.isAvailable();

  Future<bool> hasSavedLogin() async => (await _store.read()) != null;

  /// Solo confirma la identidad (pantalla de bloqueo al abrir la app).
  Future<BiometricResult> unlock() =>
      _authenticator.authenticate(_unlockReason);

  /// Confirma la huella y guarda las credenciales. `false` si no se confirmó.
  Future<bool> enable(SavedLogin login) async {
    final result = await _authenticator.authenticate(_enableReason);
    if (result != BiometricResult.success) return false;
    await _store.write(login);
    return true;
  }

  /// Confirma la huella y devuelve las credenciales guardadas; `null` si no se confirmó o no hay.
  Future<SavedLogin?> readAfterAuthentication() async {
    final result = await _authenticator.authenticate(_unlockReason);
    if (result != BiometricResult.success) return null;
    return _store.read();
  }

  Future<void> forget() => _store.clear();
}
