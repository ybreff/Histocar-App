import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/error/api_exception.dart';
import '../../domain/entities/auth_entities.dart';
import '../mappers/auth_mappers.dart';
import '../../domain/repositories/auth_repository.dart';

/// Nombre de la cookie de refresh (Firebase Hosting solo reenvía `__session`, ADR-009).
const sessionCookieName = '__session';

/// Implementación contra la API actual: el refresh token viaja SOLO en la cookie `__session`.
///
/// Puente de cookie: se lee el valor del `Set-Cookie` de la respuesta y se reenvía a mano en el
/// header `Cookie`. Funciona porque la API no valida `Origin`/CSRF (`SameSite` es una regla del
/// navegador). Cuando el backend implemente B1 (refresh en body), solo cambia esta clase.
class DioAuthRepository implements AuthRepository {
  DioAuthRepository(this._dio);

  final Dio _dio;

  @override
  Future<LoginResult> login(String identifier, String password) async {
    final res = await _send<Map<String, dynamic>>(
      'POST',
      '/auth/login',
      // `identifier`: email o usuario compuesto `usuario@codigo-del-taller`.
      data: {'identifier': identifier, 'password': password},
    );
    final body = res.data!;
    if (body['requiresWorkshopSelection'] == true) {
      return LoginWorkshopSelection(
        selectionToken: body['selectionToken'] as String,
        workshops: [
          for (final w in body['workshops'] as List)
            workshopChoiceFromJson(w as Map<String, dynamic>),
        ],
      );
    }
    if (body['requiresMfa'] == true) return const LoginMfaRequired();
    return LoginSession(_grant(res));
  }

  @override
  Future<SessionGrant> selectWorkshop(
    String selectionToken,
    String workshopId,
  ) async {
    final res = await _send<Map<String, dynamic>>(
      'POST',
      '/auth/select-workshop',
      data: {'selectionToken': selectionToken, 'workshopId': workshopId},
    );
    return _grant(res);
  }

  @override
  Future<SessionGrant> refresh(String refreshToken) async {
    final res = await _send<Map<String, dynamic>>(
      'POST',
      '/auth/refresh',
      refreshToken: refreshToken,
    );
    return _grant(res);
  }

  @override
  Future<SessionGrant> switchWorkshop({
    required String workshopId,
    required String accessToken,
    required String refreshToken,
  }) async {
    final res = await _send<Map<String, dynamic>>(
      'POST',
      '/auth/switch-workshop',
      data: {'workshopId': workshopId},
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
    return _grant(res);
  }

  @override
  Future<void> logout(String refreshToken) async {
    await _send<void>('POST', '/auth/logout', refreshToken: refreshToken);
  }

  @override
  Future<MeData> me(String accessToken) async {
    final res = await _send<Map<String, dynamic>>(
      'GET',
      '/auth/me',
      accessToken: accessToken,
    );
    return meDataFromJson(res.data!);
  }

  @override
  Future<List<WorkshopChoice>> workshops(String accessToken) async {
    final res = await _send<Map<String, dynamic>>(
      'GET',
      '/auth/workshops',
      accessToken: accessToken,
    );
    return [
      for (final w in res.data!['items'] as List)
        workshopChoiceFromJson(w as Map<String, dynamic>),
    ];
  }

  Future<Response<T>> _send<T>(
    String method,
    String path, {
    Object? data,
    String? accessToken,
    String? refreshToken,
  }) async {
    try {
      return await _dio.request<T>(
        path,
        data: data,
        options: Options(
          method: method,
          headers: {
            'Authorization': ?(accessToken == null
                ? null
                : 'Bearer $accessToken'),
            'Cookie': ?(refreshToken == null
                ? null
                : '$sessionCookieName=$refreshToken'),
          },
        ),
      );
    } catch (e) {
      throw mapDioError(e);
    }
  }

  SessionGrant _grant(Response<Map<String, dynamic>> res) {
    final token = parseSessionCookie(res.headers['set-cookie']);
    if (token == null || token.isEmpty) {
      throw ApiException(
        status: res.statusCode ?? 0,
        code: 'NO_REFRESH_COOKIE',
      );
    }
    return SessionGrant(
      session: sessionDataFromJson(res.data!),
      refreshToken: token,
    );
  }
}

/// Valor de `__session` en los `Set-Cookie`. `''` si se está borrando; `null` si no viene.
String? parseSessionCookie(List<String>? setCookies) {
  if (setCookies == null) return null;
  for (final header in setCookies) {
    final parts = header.split(';');
    final first = parts.first.trim();
    final eq = first.indexOf('=');
    if (eq <= 0 || first.substring(0, eq) != sessionCookieName) continue;
    final value = first.substring(eq + 1);
    final expired = parts.skip(1).any((p) {
      final a = p.trim().toLowerCase();
      return a == 'max-age=0' || a.startsWith('max-age=-');
    });
    return expired ? '' : value;
  }
  return null;
}
