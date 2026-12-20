import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../domain/work_order_status.dart';
import '../providers/evidence_lock_provider.dart';
import '../providers/evidence_controller.dart';
import '../../domain/logic/evidence_rules.dart';
import '../../domain/usecases/upload_engine.dart';
import '../../domain/repositories/upload_ports.dart';
import '../../domain/entities/evidence_entities.dart';
import '../../domain/repositories/capture_service.dart';

enum CaptureSource { camera, gallery }

/// Etapa y visibilidad con que se va a subir la próxima foto de [orderId]. Con la recepción firmada
/// ya no se agregan fotos de Ingreso: esa etapa se reemplaza por Diagnóstico.
({EvidenceStage stage, EvidenceVisibility visibility}) effectiveCapture(
  CaptureDraft draft,
  WorkOrderStatus status, {
  bool receptionSigned = false,
}) {
  final chosen = draft.stage ?? defaultStageFor(status);
  return (
    stage: isStageLocked(chosen, receptionSigned: receptionSigned)
        ? EvidenceStage.diagnosis
        : chosen,
    visibility: draft.visibility,
  );
}

/// Saca/elige fotos y las encola. Muestra avisos con un `SnackBar`.
Future<void> captureAndEnqueue(
  WidgetRef ref,
  BuildContext context, {
  required String orderId,
  required WorkOrderStatus status,
  required CaptureSource source,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final capture = ref.read(captureServiceProvider);
  final draft = effectiveCapture(
    ref.read(captureDraftProvider(orderId)),
    status,
    receptionSigned: ref.read(receptionSignedProvider(orderId)),
  );
  final List<CapturedFile> files;
  try {
    if (source == CaptureSource.camera) {
      final one = await capture.takePhoto();
      files = one == null ? const [] : [one];
    } else {
      files = await capture.pickFromGallery();
    }
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'No pudimos abrir la cámara o la galería. Revisá los permisos de la app.',
        ),
      ),
    );
    return;
  }
  if (files.isEmpty) return;

  final engine = ref.read(uploadEngineProvider);
  var queued = 0;
  String? rejection;
  for (final f in files) {
    try {
      await engine.enqueue(
        EnqueueRequest(
          orderId: orderId,
          path: f.path,
          fileName: f.fileName,
          mimeType: f.mimeType,
          sizeBytes: f.sizeBytes,
          stage: draft.stage,
          visibility: draft.visibility,
        ),
      );
      queued++;
    } on UploadRejected catch (e) {
      rejection = e.message;
    }
  }
  // Un solo aviso: el ScaffoldMessenger muestra de a uno y el segundo quedaría oculto detrás.
  final parts = [
    if (queued == 1) 'Foto en cola para subir.',
    if (queued > 1) '$queued fotos en cola para subir.',
    ?rejection,
  ];
  if (parts.isNotEmpty) {
    messenger.showSnackBar(SnackBar(content: Text(parts.join(' '))));
  }
}
