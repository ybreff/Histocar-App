import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../../core/i18n/api_error_messages.dart';
import '../entities/evidence_entities.dart';
import '../logic/evidence_rules.dart';
import '../entities/upload_job.dart';
import '../repositories/upload_ports.dart';
import '../repositories/evidence_repository.dart';
import '../repositories/upload_queue_store.dart';
import '../../../../core/error/api_exception.dart';

/// Se lanzó al encolar un archivo que no se puede subir (tipo o tamaño).
class UploadRejected implements Exception {
  const UploadRejected(this.reason, this.message);

  final UploadRejection reason;
  final String message;

  @override
  String toString() => 'UploadRejected($reason)';
}

/// Motor de subida de evidencias. Réplica del `engine.ts` del panel web:
///
///   preparar (comprimir / HEIC→JPEG) → `POST upload-url` → `PUT` directo al almacenamiento con los
///   headers exactos → `POST confirm`.
///
/// - Concurrencia 2; hasta [maxAttempts] intentos con espera 1, 2, 4… s (máx 30 s, ±20 %).
/// - Sin red NO gasta intentos: espera a que vuelva la conexión.
/// - 403 del almacenamiento = URL vencida → se pide otra (clave de idempotencia nueva).
/// - Errores permanentes (tipo/tamaño/permisos) quedan visibles con Reintentar / Descartar.
/// - Todo estado se persiste en [UploadQueueStore]: al reabrir la app se reanuda.
class UploadEngine {
  UploadEngine({
    required this._store,
    required this._api,
    required this._transport,
    required this._preparer,
    required this._connectivity,
    required this._files,
    required this._identity,
    Future<void> Function(Duration)? delay,
    DateTime Function()? now,
    Random? random,
    this.concurrency = 2,
    this.maxAttempts = 5,
  }) : _delay = delay ?? Future.delayed,
       _now = now ?? DateTime.now,
       _random = random ?? Random();

  final UploadQueueStore _store;
  final EvidenceRepository _api;
  final UploadTransport _transport;
  final ImagePreparer _preparer;
  final ConnectivityMonitor _connectivity;
  final FileOps _files;
  final String? Function() _identity;
  final Future<void> Function(Duration) _delay;
  final DateTime Function() _now;
  final Random _random;
  final int concurrency;
  final int maxAttempts;

  /// Progreso del `PUT` (0..1) por id de trabajo.
  final ValueNotifier<Map<String, double>> progress = ValueNotifier(const {});

  final _completed = StreamController<UploadCompleted>.broadcast();
  Stream<UploadCompleted> get completed => _completed.stream;

  final Set<String> _running = {};
  final Set<String> _cancelled = {};
  bool _pumping = false;
  bool _pumpAgain = false;
  Completer<void>? _finished;

  /// Encola un archivo ya copiado a un lugar persistente de la app. Valida tipo y tamaño.
  Future<UploadJob> enqueue(EnqueueRequest r) async {
    final identity = _identity();
    if (identity == null) throw StateError('Sin sesión');
    final rejection = validateForUpload(
      mimeType: r.mimeType,
      sizeBytes: r.sizeBytes,
    );
    // Un HEIC/imagen grande se comprime antes de subir: el límite duro se valida tras preparar.
    final tooLargeButCompressible =
        rejection == UploadRejection.tooLarge && isImageMime(r.mimeType);
    if (rejection != null && !tooLargeButCompressible) {
      throw UploadRejected(
        rejection,
        uploadRejectionMessage(rejection, r.mimeType),
      );
    }
    final job = UploadJob(
      id: _newId(),
      identity: identity,
      orderId: r.orderId,
      path: r.path,
      fileName: r.fileName,
      mimeType: r.mimeType,
      sizeBytes: r.sizeBytes,
      stage: r.mimeType == pdfMime ? EvidenceStage.document : r.stage,
      visibility: r.mimeType == pdfMime
          ? EvidenceVisibility.internal
          : r.visibility,
      createdAt: _now(),
    );
    await _store.put(job);
    unawaited(resume());
    return job;
  }

  /// Procesa lo pendiente de la identidad actual (al abrir la app, al volver la red, al encolar).
  /// Si se llama mientras ya está procesando, vuelve a revisar al terminar (no pierde trabajos nuevos).
  Future<void> resume() async {
    if (_pumping) {
      _pumpAgain = true;
      return;
    }
    _pumping = true;
    try {
      do {
        _pumpAgain = false;
        await _startPending();
      } while (_pumpAgain);
    } finally {
      _pumping = false;
    }
  }

  Future<void> _startPending() async {
    final identity = _identity();
    if (identity == null) return;
    for (final job in await _store.all(identity)) {
      if (_running.length >= concurrency) break;
      if (job.isFailed || _running.contains(job.id)) continue;
      _running.add(job.id);
      unawaited(_run(job.copy()));
    }
  }

  Future<void> retry(String id) async {
    final job = await _store.get(id);
    if (job == null || !job.isFailed) return;
    job
      ..attempts = 0
      ..errorCode = null
      ..errorMessage = null
      ..status = UploadJobStatus.queued;
    await _store.put(job);
    unawaited(resume());
  }

  Future<void> discard(String id) async {
    final job = await _store.get(id);
    if (job == null) return;
    if (_running.contains(id)) {
      _cancelled.add(id);
    }
    _setProgress(id, null);
    await _store.delete(id);
    await _safeDelete(job.path);
  }

  /// Completa cuando no queda ningún trabajo corriendo. Un trabajo esperando red sigue "corriendo":
  /// en pruebas, restablecer la conexión antes de llamar. Solo para pruebas.
  Future<void> idle() async {
    while (true) {
      await Future<void>.delayed(Duration.zero);
      if (_running.isEmpty && !_pumping) return;
      _finished ??= Completer<void>();
      await _finished!.future;
    }
  }

  // --- ejecución de un trabajo ---

  Future<void> _run(UploadJob job) async {
    try {
      await _process(job);
    } catch (e) {
      // Cualquier error no previsto no debe dejar el trabajo colgado.
      await _fail(
        job,
        'UNEXPECTED',
        'Ocurrió un error inesperado. Probá de nuevo.',
      );
    } finally {
      _running.remove(job.id);
      _cancelled.remove(job.id);
      final done = _finished;
      _finished = null;
      done?.complete();
      unawaited(resume());
    }
  }

  Future<void> _process(UploadJob job) async {
    while (true) {
      if (_cancelled.contains(job.id)) return;
      if (!await _files.exists(job.path)) {
        return _fail(
          job,
          'FILE_MISSING',
          'El archivo ya no está en el dispositivo.',
        );
      }
      try {
        if (!job.prepared) {
          await _prepare(job);
        }
        if (!job.hasTicket) {
          if (job.evidenceId != null) {
            // Reanudación sin URL vigente: quizá el PUT ya terminó. Confirmar es idempotente.
            if (await _tryConfirmExisting(job)) return;
          }
          await _requestTicket(job);
        } else if (job.expiresAt!.isBefore(_now())) {
          // URL vencida durante una pausa: confirmar por si ya se subió; si no, pedir otra.
          if (await _tryConfirmExisting(job)) return;
          await _requestTicket(job);
        }
        await _upload(job);
        if (_cancelled.contains(job.id)) return;
        await _confirm(job);
        return;
      } on _Retry catch (r) {
        if (r.fatal != null) {
          return _fail(job, r.fatal!.$1, r.fatal!.$2);
        }
        if (r.waitForNetwork) {
          await _waitOnline();
          continue;
        }
        job.attempts++;
        if (job.attempts >= maxAttempts) {
          return _fail(
            job,
            'MAX_ATTEMPTS',
            'No pudimos subir el archivo. Revisá tu conexión y reintentá.',
          );
        }
        await _save(job);
        if (r.backoff) {
          await _delay(backoffDelay(job.attempts, random: _random));
        }
      }
    }
  }

  /// Guarda el estado del trabajo salvo que el usuario lo haya descartado en el medio.
  Future<void> _save(UploadJob job) async {
    if (_cancelled.contains(job.id)) return;
    await _store.put(job);
  }

  Future<void> _prepare(UploadJob job) async {
    job.status = UploadJobStatus.preparing;
    await _save(job);
    final action = decidePreparation(
      mimeType: job.mimeType,
      sizeBytes: job.sizeBytes,
    );
    if (action != PrepareAction.keep) {
      try {
        final out = await _preparer.prepare(
          path: job.path,
          fileName: job.fileName,
          mimeType: job.mimeType,
          sizeBytes: job.sizeBytes,
          convertOnly: action == PrepareAction.convertToJpeg,
        );
        final old = job.path;
        job
          ..path = out.path
          ..mimeType = out.mimeType
          ..sizeBytes = out.sizeBytes
          ..fileName = out.fileName;
        if (old != out.path) {
          await _safeDelete(old);
        }
      } catch (_) {
        throw const _Retry.fatal(
          'PREPARE_FAILED',
          'No pudimos procesar la imagen. Sacá la foto de nuevo.',
        );
      }
    }
    final rejection = validateForUpload(
      mimeType: job.mimeType,
      sizeBytes: job.sizeBytes,
    );
    if (rejection != null) {
      throw _Retry.fatal(
        rejection.name,
        uploadRejectionMessage(rejection, job.mimeType),
      );
    }
    job.prepared = true;
    await _save(job);
  }

  Future<void> _requestTicket(UploadJob job) async {
    try {
      final t = await _api.createUploadUrl(
        job.orderId,
        mimeType: job.mimeType,
        sizeBytes: job.sizeBytes,
        stage: job.stage,
        visibility: job.visibility,
        fileName: job.fileName,
        idempotencyKey: job.urlKey,
      );
      job
        ..evidenceId = t.evidenceId
        ..uploadUrl = t.uploadUrl
        ..headers = t.headers
        ..expiresAt = t.expiresAt;
      await _save(job);
    } catch (e) {
      throw await _classifyApi(e);
    }
  }

  Future<void> _upload(UploadJob job) async {
    job.status = UploadJobStatus.uploading;
    await _save(job);
    final length = await _files.length(job.path);
    if (length != job.sizeBytes) {
      // El PUT firma el tamaño exacto: se corrige con el real del archivo preparado.
      throw const _Retry.fatal(
        'SIZE_CHANGED',
        'El archivo cambió mientras se subía. Sacá la foto de nuevo.',
      );
    }
    _setProgress(job.id, 0);
    try {
      await _transport.put(
        url: job.uploadUrl!,
        headers: job.headers!,
        path: job.path,
        length: length,
        onProgress: (f) => _setProgress(job.id, f),
      );
    } on UploadTransportException catch (e) {
      _setProgress(job.id, null);
      switch (e.kind) {
        case TransportFailure.network:
          throw await _networkRetry();
        case TransportFailure.expired:
          // La URL venció o la firma no sirve: el archivo NO llegó. Pedir otra con clave nueva
          // (la evidencia anterior queda PENDING_UPLOAD y la limpieza diaria la descarta).
          job
            ..clearTicket()
            ..evidenceId = null
            ..urlAttempt += 1;
          await _save(job);
          throw const _Retry.immediate();
        case TransportFailure.server:
          throw const _Retry.backoff();
        case TransportFailure.rejected:
          throw _Retry.fatal(
            'STORAGE_REJECTED',
            'El almacenamiento rechazó el archivo (${e.status}). Sacá la foto de nuevo.',
          );
      }
    }
    _setProgress(job.id, 1);
  }

  Future<void> _confirm(UploadJob job) async {
    job.status = UploadJobStatus.confirming;
    await _save(job);
    try {
      await _api.confirm(
        job.orderId,
        job.evidenceId!,
        idempotencyKey: job.confirmKey(job.evidenceId!),
      );
    } catch (e) {
      final api = asApiException(e);
      if (api.code == 'EVIDENCE_NOT_UPLOADED') {
        job
          ..clearTicket()
          ..evidenceId = null
          ..urlAttempt += 1;
        await _save(job);
        throw const _Retry.immediate();
      }
      throw await _classifyApi(e);
    }
    await _complete(job);
  }

  /// `true` si la evidencia ya estaba subida y quedó confirmada.
  Future<bool> _tryConfirmExisting(UploadJob job) async {
    try {
      await _api.confirm(
        job.orderId,
        job.evidenceId!,
        idempotencyKey: job.confirmKey(job.evidenceId!),
      );
    } catch (e) {
      final api = asApiException(e);
      if (api.code == 'EVIDENCE_NOT_UPLOADED') {
        job
          ..clearTicket()
          ..evidenceId = null
          ..urlAttempt += 1;
        await _save(job);
        return false;
      }
      throw await _classifyApi(e);
    }
    await _complete(job);
    return true;
  }

  Future<void> _complete(UploadJob job) async {
    final evidenceId = job.evidenceId!;
    _setProgress(job.id, null);
    await _store.delete(job.id);
    await _safeDelete(job.path);
    _completed.add(
      UploadCompleted(orderId: job.orderId, evidenceId: evidenceId),
    );
  }

  Future<void> _fail(UploadJob job, String code, String message) async {
    job
      ..status = UploadJobStatus.failed
      ..errorCode = code
      ..errorMessage = message;
    _setProgress(job.id, null);
    await _save(job);
  }

  Future<_Retry> _classifyApi(Object e) async {
    final api = asApiException(e);
    if (api.isNetwork) return _networkRetry();
    if (api.isRateLimited || api.isServerError) return const _Retry.backoff();
    return _Retry.fatal(api.code ?? 'HTTP_${api.status}', apiErrorMessage(api));
  }

  /// Sin conexión: esperar sin gastar intentos. Con conexión declarada pero fallando: contar.
  Future<_Retry> _networkRetry() async {
    if (!await _connectivity.isOnline()) return const _Retry.network();
    return const _Retry.backoff();
  }

  Future<void> _waitOnline() async {
    if (await _connectivity.isOnline()) return;
    await _connectivity.onlineChanges.firstWhere((online) => online);
  }

  void _setProgress(String id, double? value) {
    final next = {...progress.value};
    if (value == null) {
      next.remove(id);
    } else {
      next[id] = value;
    }
    progress.value = next;
  }

  Future<void> _safeDelete(String path) async {
    try {
      await _files.delete(path);
    } catch (_) {
      // Un residuo en disco no debe romper el flujo.
    }
  }

  String _newId() =>
      '${_now().microsecondsSinceEpoch.toRadixString(36)}${_random.nextInt(1 << 32).toRadixString(36)}';

  void dispose() {
    _completed.close();
    progress.dispose();
  }
}

/// Decisión interna tras un fallo: qué hacer a continuación.
class _Retry implements Exception {
  const _Retry.network() : waitForNetwork = true, backoff = false, fatal = null;
  const _Retry.backoff() : waitForNetwork = false, backoff = true, fatal = null;
  const _Retry.immediate()
    : waitForNetwork = false,
      backoff = false,
      fatal = null;
  const _Retry.fatal(String code, String message)
    : waitForNetwork = false,
      backoff = false,
      fatal = (code, message);

  final bool waitForNetwork;
  final bool backoff;
  final (String, String)? fatal;
}
