import 'dart:convert';

import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../error/api_exception.dart';

/// Convierte errores de Dio en [ApiException] (problem+json o red).
class ProblemDetailsInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final res = err.response;
    final ApiException mapped = res == null
        ? const ApiException.network()
        : ApiException.fromProblem(res.statusCode ?? 0, _decodeBody(res.data));
    handler.reject(
      DioException(
        requestOptions: err.requestOptions,
        response: res,
        type: err.type,
        error: mapped,
        message: mapped.toString(),
      ),
    );
  }
}

/// En descargas binarias (PDF) el cuerpo de un error llega como bytes: se decodifica el JSON
/// (`problem+json`) para no perder el `code`. Si no es JSON, se devuelve tal cual.
Object? _decodeBody(Object? data) {
  if (data is List<int>) {
    try {
      return jsonDecode(utf8.decode(data));
    } catch (_) {
      return null;
    }
  }
  return data;
}

/// Crea el cliente HTTP base. [interceptors] se insertan ANTES del mapeo de errores
/// (p. ej. auth/refresh, que necesita ver la respuesta original).
Dio createDio(
  AppConfig config, {
  List<Interceptor> Function(Dio dio)? interceptors,
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: config.apiBaseUrl,
      connectTimeout: config.apiConnectTimeout,
      receiveTimeout: config.apiReceiveTimeout,
      sendTimeout: config.apiSendTimeout,
      headers: {'X-Client': 'mobile', 'Accept': 'application/json'},
    ),
  );
  if (interceptors != null) dio.interceptors.addAll(interceptors(dio));
  dio.interceptors.add(ProblemDetailsInterceptor());
  return dio;
}

/// Cliente HTTP para el `PUT` directo al almacenamiento (URL firmada): sin base URL ni interceptores
/// de auth, con timeouts propios (un archivo grande tarda más que una llamada a la API).
Dio createUploadDio(AppConfig config) => Dio(
  BaseOptions(
    connectTimeout: config.uploadConnectTimeout,
    sendTimeout: config.uploadSendTimeout,
    receiveTimeout: config.uploadReceiveTimeout,
  ),
);

/// Capa de datos: convierte cualquier error capturado de una llamada Dio en [ApiException]
/// (desenvuelve el que dejó `ProblemDetailsInterceptor`). El resto de las capas usa `asApiException`.
ApiException mapDioError(Object error) {
  if (error is ApiException) return error;
  if (error is DioException && error.error is ApiException) {
    return error.error as ApiException;
  }
  return const ApiException.network();
}
