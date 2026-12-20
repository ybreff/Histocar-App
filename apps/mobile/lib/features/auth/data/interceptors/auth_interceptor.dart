import 'package:dio/dio.dart';

import '../../domain/usecases/session_manager.dart';

const _retriedKey = 'auth_retried';

/// Añade el Bearer y, ante un 401, renueva el access token UNA vez y reintenta la solicitud.
/// Debe ir antes de `ProblemDetailsInterceptor` para ver la respuesta original.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({required this.session, required this.dio});

  final SessionManager session;
  final Dio dio;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = session.accessToken;
    if (token != null && !options.headers.containsKey('Authorization')) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final req = err.requestOptions;
    if (err.response?.statusCode != 401 || req.extra[_retriedKey] == true) {
      return handler.next(err);
    }
    // Si otra solicitud ya renovó el token mientras esta volaba, solo se reintenta con el vigente.
    final sentWith = req.headers['Authorization'];
    final current = session.accessToken;
    final alreadyRefreshed = current != null && sentWith != 'Bearer $current';
    if (!alreadyRefreshed) {
      final outcome = await session.refreshAccessToken();
      if (outcome != RefreshOutcome.ok) {
        return handler.next(err);
      }
    }

    final retry = req.copyWith(
      headers: {
        ...req.headers,
        'Authorization': 'Bearer ${session.accessToken}',
      },
      extra: {...req.extra, _retriedKey: true},
    );
    try {
      handler.resolve(await dio.fetch<dynamic>(retry));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
