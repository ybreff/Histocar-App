/// Guarda la credencial de refresh (Keychain/Keystore). El access token vive solo en memoria.
abstract interface class RefreshTokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}
