import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../../../../core/ui/state_views.dart';
import '../../../orders/domain/entities/order_entities.dart';
import '../providers/estimate_controller.dart';
import '../../domain/entities/estimate_entities.dart';
import 'estimate_editor.dart';
import 'estimate_view.dart';
import '../../../../core/utils/idempotency_keys.dart';
import '../../../auth/domain/entities/permissions.dart';
import '../../../../core/error/api_exception.dart';

/// Pestaña "Presupuesto": versiones, crear (en blanco, con los trabajos de la orden o copiando una
/// versión), editar el borrador, enviar y registrar la respuesta del cliente. Con `estimates.read`.
class EstimateTab extends ConsumerStatefulWidget {
  const EstimateTab({required this.order, super.key});

  final WorkOrderDetail order;

  @override
  ConsumerState<EstimateTab> createState() => _EstimateTabState();
}

class _EstimateTabState extends ConsumerState<EstimateTab>
    with AutomaticKeepAliveClientMixin {
  final _keys = IdempotencyKeys();
  String? _selectedId;
  bool _creating = false;

  @override
  bool get wantKeepAlive => true;

  String get _orderId => widget.order.id;

  /// Versión mostrada: la elegida si sigue existiendo; si no, el borrador abierto o la más nueva.
  EstimateSummary? _current(List<EstimateSummary> versions) {
    if (versions.isEmpty) return null;
    return versions.where((v) => v.id == _selectedId).firstOrNull ??
        versions.where((v) => v.status == EstimateStatus.draft).firstOrNull ??
        versions.first;
  }

  Future<void> _create({String? copyFrom, bool fromItems = false}) async {
    if (_creating) return;
    setState(() => _creating = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final created = await ref
          .read(estimatesRepositoryProvider)
          .create(
            _orderId,
            copyFromEstimateId: copyFrom,
            fromWorkOrderItems: fromItems,
            idempotencyKey: _keys.keyFor('$_orderId|$copyFrom|$fromItems'),
          );
      _keys.renew();
      ref.invalidate(estimateVersionsProvider(_orderId));
      if (mounted) setState(() => _selectedId = created.id);
      messenger.showSnackBar(const SnackBar(content: Text('Borrador creado')));
    } catch (e) {
      final api = asApiException(e);
      if (api.code == 'ESTIMATE_DRAFT_EXISTS') {
        // Ya había un borrador: se abre para completarlo.
        ref.invalidate(estimateVersionsProvider(_orderId));
        if (mounted) setState(() => _selectedId = null);
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Ya hay un borrador abierto: lo abrimos para que lo completes.',
            ),
          ),
        );
      } else {
        messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(api))));
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final versions = ref.watch(estimateVersionsProvider(_orderId));
    return versions.when(
      skipLoadingOnReload: true,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(
        title: 'No pudimos cargar los presupuestos.',
        message: apiErrorMessage(e),
        onRetry: () => ref.invalidate(estimateVersionsProvider(_orderId)),
      ),
      data: _body,
    );
  }

  Widget _body(List<EstimateSummary> versions) {
    final canWrite =
        ref.watch(canProvider(Perm.estimatesWrite)) &&
        !widget.order.status.isTerminal;
    final hasDraft = versions.any((v) => v.status == EstimateStatus.draft);
    final current = _current(versions);

    final createButton = canWrite && !hasDraft
        ? _CreateMenu(
            busy: _creating,
            copyVersion: current?.version,
            onBlank: () => _create(),
            onFromItems: () => _create(fromItems: true),
            onCopy: current == null
                ? null
                : () => _create(copyFrom: current.id),
          )
        : null;

    if (current == null) {
      return EmptyView(
        title: 'Todavía no hay presupuestos',
        description: widget.order.status.isTerminal
            ? 'La orden está cerrada: ya no se pueden crear presupuestos.'
            : 'Esta orden todavía no tiene presupuestos.',
        action: createButton,
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey(current.id),
                  initialValue: current.id,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Versión del presupuesto',
                  ),
                  items: [
                    for (final v in versions)
                      DropdownMenuItem(
                        value: v.id,
                        child: Text(
                          v.optionLabel,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) => setState(() => _selectedId = id),
                ),
              ),
              if (createButton != null) ...[
                const SizedBox(width: 8),
                createButton,
              ],
            ],
          ),
        ),
        Expanded(
          child: _Detail(
            order: widget.order,
            summary: current,
            onDiscarded: () => setState(() => _selectedId = null),
          ),
        ),
      ],
    );
  }
}

class _Detail extends ConsumerWidget {
  const _Detail({
    required this.order,
    required this.summary,
    required this.onDiscarded,
  });

  final WorkOrderDetail order;
  final EstimateSummary summary;
  final VoidCallback onDiscarded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (orderId: order.id, id: summary.id);
    final detail = ref.watch(estimateDetailProvider(key));
    final canWrite =
        ref.watch(canProvider(Perm.estimatesWrite)) && !order.status.isTerminal;
    return detail.when(
      skipLoadingOnReload: true,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(
        title: 'No pudimos cargar este presupuesto.',
        message: apiErrorMessage(e),
        onRetry: () => ref.invalidate(estimateDetailProvider(key)),
      ),
      data: (e) => (e.status == EstimateStatus.draft && canWrite)
          ? EstimateEditor(
              orderId: order.id,
              estimate: e,
              onDiscarded: onDiscarded,
            )
          : EstimateView(order: order, estimate: e),
    );
  }
}

/// "Nuevo presupuesto": en blanco, con los trabajos de la orden o copiando la versión mostrada.
class _CreateMenu extends StatelessWidget {
  const _CreateMenu({
    required this.busy,
    required this.copyVersion,
    required this.onBlank,
    required this.onFromItems,
    required this.onCopy,
  });

  final bool busy;
  final int? copyVersion;
  final VoidCallback onBlank;
  final VoidCallback onFromItems;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      tooltip: 'Nuevo presupuesto',
      enabled: !busy,
      onSelected: (i) => switch (i) {
        0 => onBlank(),
        1 => onFromItems(),
        _ => onCopy?.call(),
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 0, child: Text('En blanco')),
        const PopupMenuItem(
          value: 1,
          child: Text('Con los trabajos de la orden'),
        ),
        if (onCopy != null)
          PopupMenuItem(
            value: 2,
            child: Text('Copiar la versión $copyVersion'),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          borderRadius: BorderRadius.circular(8),
        ),
        child: busy
            ? const SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, color: Colors.white, size: 18),
                  SizedBox(width: 4),
                  Text(
                    'Nuevo presupuesto',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
      ),
    );
  }
}
