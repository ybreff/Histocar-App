import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/repositories/saved_login_store.dart';

/// Keystore (Android) / Keychain (iOS) vía `flutter_secure_storage`.
class SecureSavedLoginStore implements SavedLoginStore {
  SecureSavedLoginStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'biometric_login';
  final FlutterSecureStorage _storage;

  @override
  Future<SavedLogin?> read() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return SavedLogin(
        identifier: json['identifier'] as String,
        password: json['password'] as String,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(SavedLogin login) => _storage.write(
    key: _key,
    value: jsonEncode({
      'identifier': login.identifier,
      'password': login.password,
    }),
  );

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      // Sin almacenamiento disponible no hay nada que borrar.
    }
  }
}

class InMemorySavedLoginStore implements SavedLoginStore {
  InMemorySavedLoginStore([this._login]);

  SavedLogin? _login;

  @override
  Future<SavedLogin?> read() async => _login;

  @override
  Future<void> write(SavedLogin login) async => _login = login;

  @override
  Future<void> clear() async => _login = null;
}
