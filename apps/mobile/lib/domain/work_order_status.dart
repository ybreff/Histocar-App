/// Máquina de estados de la orden. Espejo de
/// `GestionTM/packages/contracts/src/state-machines/work-order.ts`.
///
/// El servidor es la autoridad: la app muestra `WorkOrderDto.allowedTransitions` y usa esto solo
/// como respaldo y para validación previa.
enum WorkOrderStatus {
  received('RECEIVED', 'Recibida', 'Recibido'),
  diagnosing('DIAGNOSING', 'En diagnóstico', 'En diagnóstico'),
  awaitingApproval(
    'AWAITING_APPROVAL',
    'Esperando aprobación',
    'Esperando tu aprobación',
  ),
  inRepair('IN_REPAIR', 'En reparación', 'En reparación'),
  waitingParts('WAITING_PARTS', 'Esperando repuestos', 'Esperando repuestos'),
  readyForPickup(
    'READY_FOR_PICKUP',
    'Lista para retirar',
    'Listo para retirar',
  ),
  delivered('DELIVERED', 'Entregada', 'Entregado'),
  cancelled('CANCELLED', 'Cancelada', 'Cancelado');

  const WorkOrderStatus(this.wire, this.label, this._publicLabel);

  /// Valor que viaja en la API.
  final String wire;

  /// Etiqueta para el personal del taller.
  final String label;
  final String _publicLabel;

  static WorkOrderStatus? tryParse(String? wire) {
    for (final s in values) {
      if (s.wire == wire) return s;
    }
    return null;
  }

  /// Estado que ve el propietario en el portal. `waitingParts` se muestra como "En reparación"
  /// salvo que el taller lo publique (`showWaitingParts`).
  String publicLabel({bool showWaitingParts = false}) {
    if (this == waitingParts && !showWaitingParts) return inRepair._publicLabel;
    return _publicLabel;
  }

  List<WorkOrderStatus> get allowedTransitions => workOrderTransitions[this]!;

  bool get isTerminal => allowedTransitions.isEmpty;

  /// El stock de los repuestos del inventario ya salió (de la reparación en adelante). Espejo de
  /// `STOCK_CONSUMING_STATUSES`: el cliente aprobó y el repuesto se descuenta al entrar en reparación.
  bool get consumesStock =>
      this == inRepair ||
      this == waitingParts ||
      this == readyForPickup ||
      this == delivered;

  /// Siguiente estado sugerido por la UI (mismo criterio que el panel web).
  WorkOrderStatus? get suggestedNext => switch (this) {
    received => diagnosing,
    diagnosing => inRepair,
    awaitingApproval => inRepair,
    inRepair => readyForPickup,
    waitingParts => inRepair,
    readyForPickup => delivered,
    delivered || cancelled => null,
  };
}

const Map<WorkOrderStatus, List<WorkOrderStatus>> workOrderTransitions = {
  WorkOrderStatus.received: [
    WorkOrderStatus.diagnosing,
    WorkOrderStatus.cancelled,
  ],
  WorkOrderStatus.diagnosing: [
    WorkOrderStatus.awaitingApproval,
    WorkOrderStatus.inRepair,
    WorkOrderStatus.cancelled,
  ],
  WorkOrderStatus.awaitingApproval: [
    WorkOrderStatus.inRepair,
    WorkOrderStatus.diagnosing,
    WorkOrderStatus.cancelled,
  ],
  WorkOrderStatus.inRepair: [
    WorkOrderStatus.waitingParts,
    WorkOrderStatus.readyForPickup,
  ],
  WorkOrderStatus.waitingParts: [WorkOrderStatus.inRepair],
  WorkOrderStatus.readyForPickup: [
    WorkOrderStatus.delivered,
    WorkOrderStatus.inRepair,
  ],
  WorkOrderStatus.delivered: [],
  WorkOrderStatus.cancelled: [],
};

/// `AWAITING_APPROVAL -> IN_REPAIR` exige presupuesto aprobado o `approvalOverride`.
bool transitionRequiresApproval(WorkOrderStatus from, WorkOrderStatus to) =>
    from == WorkOrderStatus.awaitingApproval && to == WorkOrderStatus.inRepair;

enum TransitionRejection {
  terminalStatus,
  sameStatus,
  notAllowed,
  approvalRequired,
}

sealed class TransitionDecision {
  const TransitionDecision();
}

final class TransitionAllowed extends TransitionDecision {
  const TransitionAllowed({
    required this.approvalOverrideUsed,
    required this.approvedByEstimate,
  });

  final bool approvalOverrideUsed;
  final bool approvedByEstimate;
}

final class TransitionRejected extends TransitionDecision {
  const TransitionRejected(this.reason, this.allowed);

  final TransitionRejection reason;
  final List<WorkOrderStatus> allowed;
}

/// Decide si `from -> to` es válida. Port literal de `evaluateTransition`.
TransitionDecision evaluateTransition(
  WorkOrderStatus from,
  WorkOrderStatus to, {
  bool approvalOverride = false,
  bool estimateApproved = false,
}) {
  final allowed = from.allowedTransitions;
  if (from.isTerminal) {
    return TransitionRejected(TransitionRejection.terminalStatus, allowed);
  }
  if (from == to) {
    return TransitionRejected(TransitionRejection.sameStatus, allowed);
  }
  if (!allowed.contains(to)) {
    return TransitionRejected(TransitionRejection.notAllowed, allowed);
  }
  if (transitionRequiresApproval(from, to)) {
    if (estimateApproved) {
      return const TransitionAllowed(
        approvalOverrideUsed: false,
        approvedByEstimate: true,
      );
    }
    if (!approvalOverride) {
      return TransitionRejected(TransitionRejection.approvalRequired, allowed);
    }
    return const TransitionAllowed(
      approvalOverrideUsed: true,
      approvedByEstimate: false,
    );
  }
  return const TransitionAllowed(
    approvalOverrideUsed: false,
    approvedByEstimate: false,
  );
}
