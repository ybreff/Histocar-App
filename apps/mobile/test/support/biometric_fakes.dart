import 'package:gestiontm_mobile/features/auth/domain/repositories/biometric_authenticator.dart';

/// Autenticador biométrico programable. Por defecto el teléfono NO lo soporta (como casi todos los
/// tests): `supported = true` lo habilita y `nextResult` define qué responde el diálogo del sistema.
class FakeBiometricAuthenticator implements BiometricAuthenticator {
  FakeBiometricAuthenticator({this.supported = false});

  bool supported;
  BiometricResult nextResult = BiometricResult.success;
  int authenticateCalls = 0;
  final reasons = <String>[];

  @override
  Future<bool> isAvailable() async => supported;

  @override
  Future<BiometricResult> authenticate(String reason) async {
    authenticateCalls++;
    reasons.add(reason);
    return nextResult;
  }
}
