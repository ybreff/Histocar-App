import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/features/evidence/domain/logic/evidence_rules.dart';
import 'package:gestiontm_mobile/features/evidence/domain/usecases/upload_engine.dart';
import 'package:gestiontm_mobile/features/evidence/domain/entities/upload_job.dart';
import 'package:gestiontm_mobile/features/evidence/domain/repositories/upload_ports.dart';
import 'package:gestiontm_mobile/features/evidence/domain/entities/evidence_entities.dart';

import '../../support/upload_fakes.dart';

class Rig {
  Rig({this.identity = 'u1/w1', this.concurrency = 2}) {
    preparer = FakePreparer(files);
    transport = FakeTransport((_, _, _) async {});
    engine = UploadEngine(
      store: store,
      api: api,
      transport: transport,
      preparer: preparer,
      connectivity: connectivity,
      files: files,
      identity: () => identity,
      delay: (d) async => delays.add(d),
      now: () => clock,
      random: Random(1),
      concurrency: concurrency,
    );
    api.now = () => clock;
  }

  String? identity;
  final int concurrency;
  final store = InMemoryUploadQueueStore();
  final api = FakeEvidenceRepository();
  final files = FakeFiles();
  final connectivity = FakeConnectivity();
  late final FakePreparer preparer;
  late final FakeTransport transport;
  late final UploadEngine engine;
  final delays = <Duration>[];
  DateTime clock = DateTime.utc(2026, 12, 5, 12);

  Future<UploadJob> enqueue({
    String name = 'foto.jpg',
    String mime = 'image/jpeg',
    int size = 800000,
    String orderId = 'order-1',
    EvidenceStage stage = EvidenceStage.repair,
    EvidenceVisibility visibility = EvidenceVisibility.internal,
  }) {
    final path = '/app/uploads/$name-${files.files.length}';
    files.files[path] = size;
    return engine.enqueue(
      EnqueueRequest(
        orderId: orderId,
        path: path,
        fileName: name,
        mimeType: mime,
        sizeBytes: size,
        stage: stage,
        visibility: visibility,
      ),
    );
  }

  UploadJob? job(String id) => store.jobs[id];
}

void main() {
  test(
    'camino feliz: ticket → PUT con headers exactos → confirm; limpia y avisa',
    () async {
      final r = Rig();
      final completed = <UploadCompleted>[];
      r.engine.completed.listen(completed.add);
      final j = await r.enqueue(
        stage: EvidenceStage.diagnosis,
        visibility: EvidenceVisibility.shared,
      );
      await r.engine.idle();

      final t = r.api.ticketRequests.single;
      expect(t['orderId'], 'order-1');
      expect(t['mimeType'], 'image/jpeg');
      expect(t['sizeBytes'], 800000);
      expect(t['stage'], EvidenceStage.diagnosis);
      expect(t['visibility'], EvidenceVisibility.shared);
      expect(t['key'], 'ev-${j.id}-u1');

      final put = r.transport.puts.single;
      expect(put.url, 'http://storage.test/up/ev1');
      expect(put.headers, {
        'Content-Type': 'image/jpeg',
        'x-goog-content-length-range': '800000,800000',
      });
      expect(put.length, 800000);

      expect(r.api.confirmRequests.single['key'], 'ev-${j.id}-c-ev1');
      expect(r.store.jobs, isEmpty);
      expect(r.files.deleted, contains(put.path));
      expect(r.preparer.calls, isEmpty); // JPEG liviano: se sube tal cual
      await Future<void>.delayed(Duration.zero);
      expect(completed.single.orderId, 'order-1');
      expect(completed.single.evidenceId, 'ev1');
      expect(r.engine.progress.value, isEmpty);
    },
  );

  test('HEIC se convierte a JPEG y se sube el JPEG (no el original)', () async {
    final r = Rig();
    await r.enqueue(name: 'IMG_1.heic', mime: 'image/heic', size: 3000000);
    await r.engine.idle();
    expect(r.preparer.calls.single.convertOnly, isTrue);
    final t = r.api.ticketRequests.single;
    expect(t['mimeType'], 'image/jpeg');
    expect(t['sizeBytes'], 400000);
    expect(t['fileName'], 'IMG_1.jpg');
    expect(r.transport.puts.single.length, 400000);
    expect(
      r.files.deleted.any(
        (p) => p.contains('IMG_1.heic') && !p.endsWith('.jpg'),
      ),
      isTrue,
    );
  });

  test('imagen grande se comprime; un JPEG ya liviano no', () async {
    final r = Rig();
    await r.enqueue(name: 'grande.jpg', size: 6000000);
    await r.engine.idle();
    expect(r.preparer.calls.single.convertOnly, isFalse);
    expect(r.api.ticketRequests.single['sizeBytes'], 400000);
  });

  test('imagen enorme (> 15 MB) se encola y se comprime; si sigue grande, falla visible', () async {
    final r = Rig();
    r.preparer.outputSize = 16 * 1024 * 1024;
    final j = await r.enqueue(name: 'enorme.jpg', size: 30 * 1024 * 1024);
    await r.engine.idle();
    expect(r.job(j.id)!.isFailed, isTrue);
    expect(r.job(j.id)!.errorMessage, contains('15 MB'));
    expect(r.api.ticketRequests, isEmpty);
  });

  test('PDF > 10 MB y tipos no soportados se rechazan al encolar', () async {
    final r = Rig();
    await expectLater(
      r.enqueue(name: 'x.pdf', mime: pdfMime, size: 11 * 1024 * 1024),
      throwsA(
        isA<UploadRejected>().having(
          (e) => e.message,
          'message',
          contains('10 MB'),
        ),
      ),
    );
    await expectLater(
      r.enqueue(name: 'x.gif', mime: 'image/gif', size: 100),
      throwsA(isA<UploadRejected>()),
    );
    expect(r.store.jobs, isEmpty);
  });

  test('PDF: siempre interno y en etapa DOCUMENTO', () async {
    final r = Rig();
    await r.enqueue(
      name: 'p.pdf',
      mime: pdfMime,
      size: 500000,
      stage: EvidenceStage.repair,
      visibility: EvidenceVisibility.shared,
    );
    await r.engine.idle();
    expect(r.api.ticketRequests.single['stage'], EvidenceStage.document);
    expect(
      r.api.ticketRequests.single['visibility'],
      EvidenceVisibility.internal,
    );
  });

  test(
    'sin red: espera sin gastar intentos y retoma al volver la conexión',
    () async {
      final r = Rig();
      r.connectivity.online = false;
      var first = true;
      r.transport.handler = (_, _, _) async {
        if (first) {
          first = false;
          throw const UploadTransportException(TransportFailure.network);
        }
      };
      final j = await r.enqueue();
      await pumpEventQueue();
      expect(r.job(j.id)!.attempts, 0);
      expect(r.store.jobs, hasLength(1)); // sigue pendiente

      r.connectivity.set(true);
      await r.engine.idle();
      expect(r.store.jobs, isEmpty);
      expect(r.transport.puts, hasLength(2));
      expect(r.delays, isEmpty); // no hubo backoff: fue espera de red
    },
  );

  test('5xx del almacenamiento: backoff creciente y luego éxito', () async {
    final r = Rig();
    r.transport.handler = (call, _, _) async {
      if (call <= 2) {
        throw const UploadTransportException(TransportFailure.server, 503);
      }
    };
    await r.enqueue();
    await r.engine.idle();
    expect(r.store.jobs, isEmpty);
    expect(r.transport.puts, hasLength(3));
    expect(r.delays, hasLength(2));
    expect(
      r.delays[0].inMilliseconds,
      inInclusiveRange(800, 1200),
    ); // ~1 s ±20 %
    expect(r.delays[1].inMilliseconds, inInclusiveRange(1600, 2400)); // ~2 s
  });

  test('5 fallos seguidos: queda FALLIDA; Reintentar la completa', () async {
    final r = Rig();
    var failing = true;
    r.transport.handler = (_, _, _) async {
      if (failing) {
        throw const UploadTransportException(TransportFailure.server, 500);
      }
    };
    final j = await r.enqueue();
    await r.engine.idle();
    final failed = r.job(j.id)!;
    expect(failed.isFailed, isTrue);
    expect(failed.errorCode, 'MAX_ATTEMPTS');
    expect(r.transport.puts, hasLength(5));
    expect(r.delays, hasLength(4));

    failing = false;
    await r.engine.retry(j.id);
    await r.engine.idle();
    expect(r.store.jobs, isEmpty);
  });

  test('backoff tiene tope de 30 s', () {
    for (var n = 1; n < 12; n++) {
      expect(
        backoffDelay(n, random: Random(n)).inMilliseconds,
        lessThanOrEqualTo(36000),
      );
    }
    expect(
      backoffDelay(10, random: Random(0)).inMilliseconds,
      greaterThanOrEqualTo(24000),
    );
  });

  test('403 del almacenamiento (URL vencida): pide otra con clave de idempotencia nueva', () async {
    final r = Rig();
    r.transport.handler = (call, _, _) async {
      if (call == 1) {
        throw const UploadTransportException(TransportFailure.expired, 403);
      }
    };
    final j = await r.enqueue();
    await r.engine.idle();
    expect(r.api.ticketRequests.map((t) => t['key']), [
      'ev-${j.id}-u1',
      'ev-${j.id}-u2',
    ]);
    expect(r.transport.puts.map((p) => p.url), [
      'http://storage.test/up/ev1',
      'http://storage.test/up/ev2',
    ]);
    expect(r.api.confirmRequests.single['evidenceId'], 'ev2');
    expect(r.store.jobs, isEmpty);
  });

  test(
    'rechazo permanente del almacenamiento: falla visible sin reintentos',
    () async {
      final r = Rig();
      r.transport.handler = (_, _, _) async =>
          throw const UploadTransportException(TransportFailure.rejected, 400);
      final j = await r.enqueue();
      await r.engine.idle();
      expect(r.job(j.id)!.errorCode, 'STORAGE_REJECTED');
      expect(r.transport.puts, hasLength(1));
    },
  );

  test(
    'confirm con 422 EVIDENCE_MIME_MISMATCH: permanente con mensaje en español',
    () async {
      final r = Rig();
      r.api.onConfirm = (_) async =>
          throw apiError(422, 'EVIDENCE_MIME_MISMATCH');
      final j = await r.enqueue();
      await r.engine.idle();
      final job = r.job(j.id)!;
      expect(job.isFailed, isTrue);
      expect(job.errorCode, 'EVIDENCE_MIME_MISMATCH');
      expect(job.errorMessage, contains('no es una imagen válida'));
    },
  );

  test(
    'confirm con EVIDENCE_NOT_UPLOADED: vuelve a pedir ticket y subir',
    () async {
      final r = Rig();
      r.api.onConfirm = (call) async {
        if (call == 1) throw apiError(409, 'EVIDENCE_NOT_UPLOADED');
        return EvidenceStatus.processing;
      };
      await r.enqueue();
      await r.engine.idle();
      expect(r.api.ticketRequests, hasLength(2));
      expect(r.transport.puts, hasLength(2));
      expect(r.store.jobs, isEmpty);
    },
  );

  test('permisos (403 de la API) en upload-url: falla permanente', () async {
    final r = Rig();
    r.api.ticketError = apiError(403, 'FORBIDDEN');
    final j = await r.enqueue();
    await r.engine.idle();
    expect(r.job(j.id)!.isFailed, isTrue);
    expect(r.transport.puts, isEmpty);
  });

  test('API sin red al pedir ticket: espera la conexión', () async {
    final r = Rig();
    r.connectivity.online = false;
    r.api.ticketError = const ApiException.network();
    final j = await r.enqueue();
    await pumpEventQueue();
    expect(r.job(j.id)!.attempts, 0);
    r.connectivity.set(true);
    await r.engine.idle();
    expect(r.store.jobs, isEmpty);
    expect(r.api.ticketRequests, hasLength(2));
  });

  group('reanudación tras reiniciar la app', () {
    UploadJob stuck(Rig r, {required DateTime expiresAt}) {
      final path = '/app/uploads/viejo';
      r.files.files[path] = 500000;
      final job = UploadJob(
        id: 'old1',
        identity: 'u1/w1',
        orderId: 'order-1',
        path: path,
        fileName: 'viejo.jpg',
        mimeType: 'image/jpeg',
        sizeBytes: 500000,
        stage: EvidenceStage.repair,
        visibility: EvidenceVisibility.internal,
        createdAt: r.clock,
        status: UploadJobStatus.uploading,
        prepared: true,
        evidenceId: 'evOld',
        uploadUrl: 'http://storage.test/up/evOld',
        headers: {
          'Content-Type': 'image/jpeg',
          'x-goog-content-length-range': '500000,500000',
        },
        expiresAt: expiresAt,
      );
      r.store.jobs[job.id] = job;
      return job;
    }

    test('URL todavía vigente: sigue con el PUT de ese ticket', () async {
      final r = Rig();
      stuck(r, expiresAt: r.clock.add(const Duration(minutes: 5)));
      await r.engine.resume();
      await r.engine.idle();
      expect(r.api.ticketRequests, isEmpty);
      expect(r.transport.puts.single.url, 'http://storage.test/up/evOld');
      expect(r.api.confirmRequests.single['evidenceId'], 'evOld');
      expect(r.store.jobs, isEmpty);
    });

    test(
      'URL vencida: confirma primero (quizá ya se subió) y no vuelve a subir',
      () async {
        final r = Rig();
        stuck(r, expiresAt: r.clock.subtract(const Duration(minutes: 1)));
        await r.engine.resume();
        await r.engine.idle();
        expect(r.api.confirmRequests.single['evidenceId'], 'evOld');
        expect(r.transport.puts, isEmpty);
        expect(r.api.ticketRequests, isEmpty);
        expect(r.store.jobs, isEmpty);
      },
    );

    test(
      'URL vencida y el archivo nunca llegó: pide ticket nuevo y sube',
      () async {
        final r = Rig();
        stuck(r, expiresAt: r.clock.subtract(const Duration(minutes: 1)));
        r.api.onConfirm = (call) async {
          if (call == 1) throw apiError(409, 'EVIDENCE_NOT_UPLOADED');
          return EvidenceStatus.processing;
        };
        await r.engine.resume();
        await r.engine.idle();
        expect(r.api.ticketRequests, hasLength(1));
        expect(r.api.ticketRequests.single['key'], 'ev-old1-u2');
        expect(r.transport.puts.single.url, 'http://storage.test/up/ev1');
        expect(r.store.jobs, isEmpty);
      },
    );
  });

  test('concurrencia: nunca más de 2 PUT a la vez', () async {
    final r = Rig();
    final gate = Completer<void>();
    r.transport.handler = (_, _, _) => gate.future;
    for (var i = 0; i < 5; i++) {
      await r.enqueue(name: 'f$i.jpg');
    }
    await pumpEventQueue();
    expect(r.transport.active, 2);
    gate.complete();
    await r.engine.idle();
    expect(r.transport.maxActive, 2);
    expect(r.transport.puts, hasLength(5));
    expect(r.store.jobs, isEmpty);
  });

  test(
    'solo procesa la identidad actual (otro usuario/taller queda intacto)',
    () async {
      final r = Rig();
      final other = UploadJob(
        id: 'other',
        identity: 'u9/w9',
        orderId: 'o',
        path: '/x',
        fileName: 'x.jpg',
        mimeType: 'image/jpeg',
        sizeBytes: 1,
        stage: EvidenceStage.repair,
        visibility: EvidenceVisibility.internal,
        createdAt: r.clock,
      );
      r.files.files['/x'] = 1;
      r.store.jobs[other.id] = other;
      await r.enqueue();
      await r.engine.idle();
      expect(r.store.jobs.keys, ['other']);
      expect(r.transport.puts, hasLength(1));
    },
  );

  test('archivo que ya no existe: falla visible', () async {
    final r = Rig();
    final j = await r.enqueue();
    r.files.files.clear();
    await r.engine.idle();
    expect(r.job(j.id)?.errorCode, anyOf('FILE_MISSING', isNull));
  });

  test('descartar un trabajo que espera red no lo resucita', () async {
    final r = Rig();
    r.connectivity.online = false;
    r.transport.handler = (_, _, _) async =>
        throw const UploadTransportException(TransportFailure.network);
    final j = await r.enqueue();
    await pumpEventQueue();
    await r.engine.discard(j.id);
    r.connectivity.set(true);
    await r.engine.idle();
    expect(r.store.jobs, isEmpty);
    expect(r.api.confirmRequests, isEmpty);
  });

  test(
    'error de preparación (imagen corrupta): falla visible, no cuelga',
    () async {
      final r = Rig();
      r.preparer.error = StateError('decode');
      final j = await r.enqueue(
        name: 'x.heic',
        mime: 'image/heic',
        size: 2000000,
      );
      await r.engine.idle();
      expect(r.job(j.id)!.errorCode, 'PREPARE_FAILED');
    },
  );

  test('sin sesión no se puede encolar', () async {
    final r = Rig(identity: null);
    await expectLater(r.enqueue(), throwsA(isA<StateError>()));
  });
}
