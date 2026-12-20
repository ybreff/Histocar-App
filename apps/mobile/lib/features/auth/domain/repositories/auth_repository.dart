import '../entities/auth_entities.dart';

/// Llamadas de autenticación. Usa un `Dio` SIN interceptor de auth (evita bucles de refresh).
abstract interface class AuthRepository {
  /// [identifier]: email o usuario compuesto `usuario@codigo-del-taller`.
  Future<LoginResult> login(String identifier, String password);
  Future<SessionGrant> selectWorkshop(String selectionToken, String workshopId);
  Future<SessionGrant> refresh(String refreshToken);
  Future<SessionGrant> switchWorkshop({
    required String workshopId,
    required String accessToken,
    required String refreshToken,
  });
  Future<void> logout(String refreshToken);
  Future<MeData> me(String accessToken);
  Future<List<WorkshopChoice>> workshops(String accessToken);
}
