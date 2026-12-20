import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../auth/presentation/widgets/can.dart';
import '../../../../domain/work_order_status.dart';
import '../providers/order_detail_controller.dart';
import '../../domain/logic/status_change.dart';
import '../../domain/entities/order_entities.dart';
import '../../../../core/ui/notice_banner.dart';
import '../../../auth/domain/entities/permissions.dart';

const maxStatusNoteLength = 1000;

/// Botón principal con el siguiente estado + menú "Más" con el resto (cancelar al final).
/// Solo con `work_orders.change_status` y mientras la API permita alguna transición.
class StatusActions extends ConsumerWidget {
  const StatusActions({required this.order, super.key});

  final WorkOrderDetail order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canProvider(Perm.workOrdersChangeStatus))) {
      return const SizedBox.shrink();
    }
    final (:primary, :others) = splitTransitions(order);
    if (primary == null) return const SizedBox.shrink();
    return Row(
      children: [
        Expanded(
          child: FilledButton(
            onPressed: () =>
                showStatusChangeSheet(context, orderId: order.id, to: primary),
            child: Text('Pasar a ${primary.label}'),
          ),
        ),
        if (others.isNotEmpty) ...[
          const SizedBox(width: 8),
          PopupMenuButton<WorkOrderStatus>(
            tooltip: 'Más cambios de estado',
            onSelected: (to) =>
                showStatusChangeSheet(context, orderId: order.id, to: to),
            itemBuilder: (context) => [
              for (final s in others)
                PopupMenuItem(
                  value: s,
                  child: Text(
                    s == WorkOrderStatus.cancelled
                        ? 'Cancelar orden'
                        : 'Pasar a ${s.label}',
                    style: s == WorkOrderStatus.cancelled
                        ? TextStyle(color: Theme.of(context).colorScheme.error)
                        : null,
                  ),
                ),
            ],
            child: const SizedBox(
              height: 44,
              width: 44,
              child: Icon(
                Icons.more_vert,
                semanticLabel: 'Más cambios de estado',
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Hoja de confirmación con notas. Devuelve true si el cambio se aplicó.
Future<bool?> showStatusChangeSheet(
  BuildContext context, {
  required String orderId,
  required WorkOrderStatus to,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatusChangeSheet(orderId: orderId, to: to),
  );
}

class StatusChangeSheet extends ConsumerStatefulWidget {
  const StatusChangeSheet({required this.orderId, required this.to, super.key});

  final String orderId;
  final WorkOrderStatus to;

  @override
  ConsumerState<StatusChangeSheet> createState() => _StatusChangeSheetState();
}

class _StatusChangeSheetState extends ConsumerState<StatusChangeSheet> {
  final _note = TextEditingController();
  final _publicNote = TextEditingController();
  bool _submitting = false;
  StatusFailureInfo? _failure;

  @override
  void dispose() {
    _note.dispose();
    _publicNote.dispose();
    super.dispose();
  }

  bool get _canOverride =>
      ref.read(canProvider(Perm.workOrdersApprovalOverride));

  Future<void> _submit({bool override = false}) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _failure = null;
    });
    final notifier = ref.read(orderDetailProvider(widget.orderId).notifier);
    try {
      await notifier.changeStatus(
        widget.to,
        note: _note.text,
        publicNote: _publicNote.text,
        approvalOverride: override,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _failure = classifyStatusError(e, canOverrideApproval: _canOverride);
      });
    }
  }

  Future<void> _confirmOverride() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Registrar aprobación presencial'),
        content: const Text(
          '¿El cliente aprobó el trabajo en persona? Queda registrado en la auditoría de la orden.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sí, aprobó'),
          ),
        ],
      ),
    );
    if (ok == true) await _submit(override: true);
  }

  Future<void> _reloadAndClose() async {
    await ref.read(orderDetailProvider(widget.orderId).notifier).reload();
    if (mounted) Navigator.pop(context, false);
  }

  @override
  Widget build(BuildContext context) {
    final order = ref.watch(orderDetailProvider(widget.orderId)).value;
    final isCancel = widget.to == WorkOrderStatus.cancelled;
    final theme = Theme.of(context);
    final failure = _failure;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isCancel ? 'Cancelar la orden' : 'Pasar a ${widget.to.label}',
              style: theme.textTheme.titleLarge,
            ),
            if (order != null) ...[
              const SizedBox(height: 4),
              Text('Estado actual: ${order.status.label}'),
            ],
            const SizedBox(height: 16),
            if (failure != null) ..._failureWidgets(failure),
            TextField(
              controller: _note,
              maxLength: maxStatusNoteLength,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Nota interna (opcional)',
                helperText: 'Solo la ve el taller.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _publicNote,
              maxLength: maxStatusNoteLength,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Nota para el cliente (opcional)',
                helperText: 'La ve el propietario en el enlace de seguimiento.',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: isCancel
                  ? FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.error,
                    )
                  : null,
              onPressed: _submitting ? null : () => _submit(),
              child: _submitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(isCancel ? 'Cancelar orden' : 'Confirmar'),
            ),
            TextButton(
              onPressed: _submitting
                  ? null
                  : () => Navigator.pop(context, false),
              child: Text(isCancel ? 'Volver' : 'Cancelar'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _failureWidgets(StatusFailureInfo f) {
    if (f.needsReload) {
      return [
        NoticeBanner(
          f.message,
          tone: NoticeTone.warning,
          actionLabel: 'Recargar',
          onAction: _reloadAndClose,
        ),
      ];
    }
    if (f.failure == StatusFailure.approvalRequired && _canOverride) {
      return [
        NoticeBanner(
          f.message,
          tone: NoticeTone.warning,
          actionLabel: 'Registrar aprobación presencial',
          onAction: _submitting ? null : _confirmOverride,
        ),
      ];
    }
    return [
      NoticeBanner(
        f.message,
        tone: f.failure == StatusFailure.approvalRequired
            ? NoticeTone.warning
            : NoticeTone.error,
      ),
    ];
  }
}
