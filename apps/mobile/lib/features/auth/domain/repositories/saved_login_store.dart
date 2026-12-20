/// Credenciales guardadas para entrar sin escribirlas (solo si la persona activó el acceso con huella).
class SavedLogin {
  const SavedLogin({required this.identifier, required this.password});

  /// Email o usuario compuesto `usuario@taller`.
  final String identifier;
  final String password;
}

/// Guarda las credenciales cifradas (Keystore/Keychain). Nunca se registran ni se envían a otro lado.
abstract interface class SavedLoginStore {
  Future<SavedLogin?> read();
  Future<void> write(SavedLogin login);
  Future<void> clear();
}
