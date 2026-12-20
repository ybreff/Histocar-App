import '../../../../core/i18n/api_error_messages.dart';
import '../../../../domain/work_order_status.dart';
import '../entities/order_entities.dart';
import '../../../../core/error/api_exception.dart';

/// Opciones de cambio de estado: botón principal + menú "Más" (cancelar siempre al final).
/// Se basa en `allowedTransitions` de la API (autoridad), no en la tabla local.
({WorkOrderStatus? primary, List<WorkOrderStatus> others}) splitTransitions(
  WorkOrderDetail order,
) {
  final allowed = order.allowedTransitions;
  if (allowed.isEmpty) return (primary: null, others: const []);
  final suggested = order.status.suggestedNext;
  final primary = (suggested != null && allowed.contains(suggested))
      ? suggested
      : allowed.firstWhere(
          (s) => s != WorkOrderStatus.cancelled,
          orElse: () => allowed.first,
        );
  final others = allowed.where((s) => s != primary).toList()
    ..sort((a, b) {
      if (a == WorkOrderStatus.cancelled) return 1;
      if (b == WorkOrderStatus.cancelled) return -1;
      return 0;
    });
  return (primary: primary, others: others);
}

enum StatusFailure {
  /// 412: la orden cambió (otro usuario). Hay que recargar.
  stale,

  /// 422 `INVALID_TRANSITION`: el estado ya no permite ese cambio. Hay que recargar.
  invalidTransition,

  /// 422 `APPROVAL_REQUIRED`: falta presupuesto aprobado.
  approvalRequired,

  /// 403 `APPROVAL_OVERRIDE_FORBIDDEN`.
  overrideForbidden,

  /// 409 `WORK_ORDER_CLOSED`.
  closed,

  /// 404: ya no existe o no está asignada a este usuario.
  notFound,

  /// Sin conexión: se puede reintentar.
  network,
  other,
}

class StatusFailureInfo {
  const StatusFailureInfo(this.failure, this.message);

  final StatusFailure failure;
  final String message;

  /// ¿Hace falta recargar la orden para seguir?
  bool get needsReload =>
      failure == StatusFailure.stale ||
      failure == StatusFailure.invalidTransition ||
      failure == StatusFailure.closed;
}

StatusFailureInfo classifyStatusError(
  Object error, {
  required bool canOverrideApproval,
}) {
  final e = asApiException(error);
  if (e.isNetwork) {
    return StatusFailureInfo(StatusFailure.network, apiErrorMessage(e));
  }
  switch ((e.status, e.code)) {
    case (412, _):
      return StatusFailureInfo(StatusFailure.stale, apiErrorMessage(e));
    case (422, 'INVALID_TRANSITION'):
      return StatusFailureInfo(
        StatusFailure.invalidTransition,
        apiErrorMessage(e),
      );
    case (422, 'APPROVAL_REQUIRED'):
      return StatusFailureInfo(
        StatusFailure.approvalRequired,
        canOverrideApproval
            ? 'Para pasar a "En reparación" hace falta un presupuesto aprobado. '
                  'Si el cliente ya aprobó en persona, podés registrar la aprobación presencial.'
            : 'Para pasar a "En reparación" el cliente tiene que aprobar el presupuesto. '
                  'Pedile a recepción que lo envíe o registre la aprobación.',
      );
    case (403, 'APPROVAL_OVERRIDE_FORBIDDEN'):
      return StatusFailureInfo(
        StatusFailure.overrideForbidden,
        apiErrorMessage(e),
      );
    case (409, 'WORK_ORDER_CLOSED'):
      return StatusFailureInfo(StatusFailure.closed, apiErrorMessage(e));
    case (404, _):
      return StatusFailureInfo(StatusFailure.notFound, apiErrorMessage(e));
    default:
      return StatusFailureInfo(StatusFailure.other, apiErrorMessage(e));
  }
}
