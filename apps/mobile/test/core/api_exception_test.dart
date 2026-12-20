import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/network/api_client.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';

import '../support/fake_adapter.dart';

void main() {
  test('parsea problem+json con errores de campo y extensiones', () {
    final e = ApiException.fromProblem(422, {
      'type': 'about:blank',
      'title': 'x',
      'status': 422,
      'detail': 'no mostrar',
      'code': 'INVALID_TRANSITION',
      'requestId': 'req-1',
      'errors': [
        {'path': 'plate', 'message': 'inválida'},
      ],
      'allowed': ['DIAGNOSING'],
    });
    expect(e.status, 422);
    expect(e.code, 'INVALID_TRANSITION');
    expect(e.requestId, 'req-1');
    expect(e.fieldErrors.single.path, 'plate');
    expect(e.extensions['allowed'], ['DIAGNOSING']);
    expect(e.isUnprocessable, isTrue);
  });

  test('tolera cuerpos que no son problem+json', () {
    final e = ApiException.fromProblem(502, '<html>bad gateway</html>');
    expect(e.status, 502);
    expect(e.code, isNull);
    expect(e.isServerError, isTrue);
  });

  test('error de red', () {
    expect(const ApiException.network().isNetwork, isTrue);
  });

  test(
    'un error en una descarga binaria (cuerpo en bytes) conserva el código',
    () async {
      final adapter = FakeAdapter(
        (_) => const FakeResponse(403, {
          'code': 'ESTIMATE_FORBIDDEN',
          'requestId': 'r1',
        }),
      );
      final dio = Dio(BaseOptions(baseUrl: 'http://x'))
        ..httpClientAdapter = adapter
        ..interceptors.add(ProblemDetailsInterceptor());
      await expectLater(
        dio.get<List<int>>(
          '/estimates/1/pdf',
          options: Options(responseType: ResponseType.bytes),
        ),
        throwsA(
          isA<DioException>().having(
            (e) => (e.error as ApiException).code,
            'code',
            'ESTIMATE_FORBIDDEN',
          ),
        ),
      );
    },
  );

  test('un cuerpo binario que no es JSON no rompe el mapeo', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://x'))
      ..httpClientAdapter = _RawAdapter()
      ..interceptors.add(ProblemDetailsInterceptor());
    await expectLater(
      dio.get<List<int>>(
        '/x',
        options: Options(responseType: ResponseType.bytes),
      ),
      throwsA(
        isA<DioException>().having(
          (e) => (e.error as ApiException).status,
          'status',
          502,
        ),
      ),
    );
  });
}

class _RawAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes([0x3c, 0x68, 0x74, 0x6d, 0x6c, 0x3e], 502);

  @override
  void close({bool force = false}) {}
}
