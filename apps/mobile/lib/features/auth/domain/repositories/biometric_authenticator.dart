enum BiometricResult {
  /// La persona se autenticó con huella, rostro o el bloqueo del teléfono.
  success,

  /// Canceló o falló: no hay error que mostrar, puede reintentar.
  cancelled,

  /// El teléfono no tiene huella/rostro ni bloqueo de pantalla configurado.
  unavailable,
}

/// Confirma la identidad con el bloqueo del teléfono (huella, rostro o PIN del dispositivo).
abstract interface class BiometricAuthenticator {
  /// ¿El teléfono puede autenticar (hardware presente y algo registrado)?
  Future<bool> isAvailable();

  /// Muestra el diálogo del sistema con [reason].
  Future<BiometricResult> authenticate(String reason);
}
