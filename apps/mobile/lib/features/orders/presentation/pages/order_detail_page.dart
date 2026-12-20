import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../../core/ui/app_widgets.dart';
import '../../../../core/ui/contact_actions.dart';
import '../../../../core/ui/state_views.dart';
import '../../../../core/ui/status_badge.dart';
import '../../../../core/ui/theme.dart';
import '../providers/order_detail_controller.dart';
import '../../../../domain/work_order_status.dart';
import '../../domain/entities/order_entities.dart';
import '../../../evidence/presentation/widgets/capture_actions.dart';
import '../../../documents/presentation/widgets/pdf_menu_button.dart';
import '../../../estimates/presentation/widgets/estimate_tab.dart';
import '../../../reception/presentation/widgets/reception_tab.dart';
import '../../../evidence/presentation/widgets/evidence_tab.dart';
import '../../../evidence/presentation/widgets/upload_status_bar.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../widgets/items_tab.dart';
import '../../../../core/ui/notice_banner.dart';
import '../widgets/status_actions.dart';
import '../widgets/summary_tab.dart';
import '../../../auth/domain/entities/permissions.dart';
import '../../../../core/error/api_exception.dart';

/// Detalle de una orden: cabecera con acciones de estado + Resumen / Ítems / Historial.
/// Resumen e ítems son editables según permisos; al salir con cambios sin guardar se pide confirmar.
class OrderDetailPage extends ConsumerStatefulWidget {
  const OrderDetailPage({required this.orderId, this.initialTab, super.key});

  final String orderId;

  /// Pestaña inicial (`reception`, `photos`); p. ej. al terminar de crear una orden.
  final String? initialTab;

  @override
  ConsumerState<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends ConsumerState<OrderDetailPage> {
  bool _discarding = false;

  String get orderId => widget.orderId;

  Future<void> _confirmDiscard() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cambios sin guardar'),
        content: const Text(
          'Tenés cambios sin guardar. ¿Querés salir y descartarlos?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Seguir editando'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Descartar y salir'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      setState(() => _discarding = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(orderDetailProvider(orderId));
    final dirty = ref.watch(draftDirtyProvider(orderId)).isNotEmpty;
    return PopScope(
      canPop: !dirty || _discarding,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: detail.when(
        skipLoadingOnReload: true,
        loading: () => Scaffold(
          appBar: AppBar(title: const Text('Orden')),
          body: const Center(child: CircularProgressIndicator()),
        ),
        error: (error, _) => Scaffold(
          appBar: AppBar(title: const Text('Orden')),
          body: ErrorView(
            title: 'No pudimos cargar la orden',
            message: apiErrorMessage(error),
            // 404 = no existe o no está asignada a este usuario: reintentar no sirve.
            onRetry: _is404(error)
                ? null
                : () => ref.invalidate(orderDetailProvider(orderId)),
          ),
        ),
        data: (order) => DefaultTabController(
          // "Recepción" solo con permiso de lectura (el mecánico la puede ver).
          key: ValueKey((_hasReception, _showEstimate(order))),
          length: 4 + (_hasReception ? 1 : 0) + (_showEstimate(order) ? 1 : 0),
          initialIndex: _initialIndex(order),
          child: Builder(
            builder: (context) {
              final tabs = DefaultTabController.of(context);
              return Scaffold(
                appBar: AppBar(
                  title: Text(formatWorkOrderNumber(order.number)),
                  actions: [
                    PdfMenuButton(orderId: order.id, orderNumber: order.number),
                  ],
                  // Las pestañas quedan fijas bajo el título: son navegación, no contenido.
                  bottom: PreferredSize(
                    preferredSize: const Size.fromHeight(56),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TabBar(
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        padding: const EdgeInsets.symmetric(
                          horizontal: kPageGutter - 4,
                        ),
                        indicator: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicatorPadding: const EdgeInsets.symmetric(
                          vertical: 6,
                        ),
                        dividerColor: Colors.transparent,
                        labelPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                        ),
                        labelStyle: const TextStyle(
                          fontWeight: FontWeight.w700,
                        ),
                        tabs: [
                          const Tab(text: 'Resumen'),
                          const Tab(text: 'Ítems'),
                          const Tab(text: 'Historial'),
                          const Tab(text: 'Fotos'),
                          if (_hasReception) const Tab(text: 'Recepción'),
                          if (_showEstimate(order))
                            const Tab(text: 'Presupuesto'),
                        ],
                      ),
                    ),
                  ),
                ),
                floatingActionButton: _CameraFab(order: order, tabs: tabs),
                // La cabecera vive en el mismo scroll que el contenido de cada pestaña: toda la
                // pantalla se desplaza, no solo la parte de abajo.
                body: NestedScrollView(
                  headerSliverBuilder: (context, innerScrolled) => [
                    SliverToBoxAdapter(child: _Header(order: order)),
                    SliverToBoxAdapter(
                      child: UploadStatusBar(
                        orderId: orderId,
                        onTapFailed: () => tabs.animateTo(3),
                      ),
                    ),
                  ],
                  body: TabBarView(
                    children: [
                      SummaryTab(order: order),
                      ItemsTab(order: order),
                      _HistoryTab(orderId: orderId),
                      EvidenceTab(order: order),
                      if (_hasReception)
                        ReceptionTab(
                          order: order,
                          onShowPhotos: () => tabs.animateTo(3),
                        ),
                      if (_showEstimate(order)) EstimateTab(order: order),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  bool get _hasReception => ref.watch(canProvider(Perm.receptionRead));

  /// "Presupuesto" solo con `estimates.read` (hoy el mecánico no la tiene: 403 `ESTIMATE_FORBIDDEN`).
  bool get _hasEstimates => ref.watch(canProvider(Perm.estimatesRead));

  /// Una orden por garantía no lleva presupuesto (el cliente ya tiene el trabajo cubierto): la
  /// pestaña no se ofrece y un acceso directo a ella cae en el resumen.
  bool _showEstimate(WorkOrderDetail order) =>
      _hasEstimates && !order.isWarrantyClaim;

  int _initialIndex(WorkOrderDetail order) => switch (widget.initialTab) {
    'photos' => 3,
    'reception' => _hasReception ? 4 : 0,
    'estimate' => _showEstimate(order) ? (_hasReception ? 5 : 4) : 0,
    _ => 0,
  };

  bool _is404(Object e) => asApiException(e).status == 404;
}

class _Header extends StatelessWidget {
  const _Header({required this.order});

  final WorkOrderDetail order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phone = order.customer.phone;
    final vehicle = order.vehicle.description;
    final overdue = order.isOverdue(DateTime.now());
    final tiles = [
      StatTile(
        icon: Icons.person_outline,
        value: order.assignee?.fullName ?? 'Sin asignar',
        label: 'Asignado',
      ),
      StatTile(
        icon: Icons.event_outlined,
        value: order.promisedAt == null
            ? 'Sin fecha'
            : formatDateTime(order.promisedAt!),
        label: 'Entrega prometida',
        iconColor: overdue ? AppColors.destructive : AppColors.accent,
      ),
      StatTile(
        icon: Icons.move_to_inbox_outlined,
        value: formatDateTime(order.receivedAt),
        label: 'Recibida',
      ),
      if (order.deliveredAt != null)
        StatTile(
          icon: Icons.local_shipping_outlined,
          value: formatDateTime(order.deliveredAt!),
          label: 'Entregada',
          iconColor: AppColors.success,
        ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(kPageGutter, 4, kPageGutter, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge(order.status),
              ReceptionChip(orderId: order.id),
              if (overdue)
                Text(
                  'Vencida',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => context.push('/vehicles/${order.vehicle.id}'),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    vehicle.isEmpty
                        ? order.vehicle.plate
                        : '${order.vehicle.plate} · $vehicle',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.muted),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => context.push('/customers/${order.customer.id}'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.person,
                          size: 18,
                          color: AppColors.muted,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            order.customer.fullName,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (phone != null) ...[
                RoundIconButton(
                  tooltip: 'Llamar',
                  icon: Icons.call_outlined,
                  onPressed: () => callPhone(phone),
                ),
                const SizedBox(width: 8),
                RoundIconButton(
                  tooltip: 'WhatsApp',
                  icon: Icons.chat_outlined,
                  onPressed: () => openWhatsApp(phone),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < tiles.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: tiles[i]),
                    const SizedBox(width: 10),
                    Expanded(
                      child: i + 1 < tiles.length
                          ? tiles[i + 1]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          if (order.isWarrantyClaim && !order.status.isTerminal)
            const Padding(
              padding: EdgeInsets.only(bottom: 4),
              child: NoticeBanner(
                'Orden por garantía: no lleva presupuesto ni pide aprobación. '
                'Cuando termines el diagnóstico, pasala directo a reparación.',
              ),
            ),
          if (order.status.isTerminal)
            NoticeBanner(
              order.status == WorkOrderStatus.delivered
                  ? 'Esta orden ya fue entregada y no se puede modificar.'
                  : 'Esta orden fue cancelada y no se puede modificar.',
            )
          else
            StatusActions(order: order),
        ],
      ),
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab({required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(orderHistoryProvider(orderId));
    return history.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(
        message: apiErrorMessage(e),
        onRetry: () => ref.invalidate(orderHistoryProvider(orderId)),
      ),
      data: (entries) => RefreshIndicator(
        onRefresh: () async {
          try {
            ref.invalidate(orderHistoryProvider(orderId));
            await ref.read(orderHistoryProvider(orderId).future);
          } catch (_) {
            // El error queda visible en el estado del provider.
          }
        },
        child: entries.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(
                    height: 300,
                    child: EmptyView(
                      title: 'Sin movimientos',
                      description:
                          'Los cambios de estado de la orden aparecen acá.',
                    ),
                  ),
                ],
              )
            : ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                itemCount: entries.length,
                itemBuilder: (context, i) => _HistoryEntry(entry: entries[i]),
              ),
      ),
    );
  }
}

class _HistoryEntry extends StatelessWidget {
  const _HistoryEntry({required this.entry});

  final StatusHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (entry.fromStatus != null) ...[
                StatusBadge(entry.fromStatus!),
                const Icon(Icons.arrow_forward, size: 16),
              ],
              StatusBadge(entry.toStatus),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${formatDateTime(entry.changedAt)}${entry.changedByName == null ? '' : ' · ${entry.changedByName}'}',
            style: theme.textTheme.bodySmall,
          ),
          if (entry.note != null) ...[
            const SizedBox(height: 4),
            Text('Nota interna: ${entry.note}'),
          ],
          if (entry.publicNote != null) ...[
            const SizedBox(height: 4),
            Text('Nota para el cliente: ${entry.publicNote}'),
          ],
        ],
      ),
    );
  }
}

/// Botón de cámara flotante en las pestañas que no son "Fotos": saca una foto y la encola con la
/// etapa y visibilidad recordadas de la orden.
class _CameraFab extends ConsumerWidget {
  const _CameraFab({required this.order, required this.tabs});

  final WorkOrderDetail order;
  final TabController tabs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canProvider(Perm.evidenceUpload))) {
      return const SizedBox.shrink();
    }
    return AnimatedBuilder(
      animation: tabs.animation!,
      builder: (context, _) {
        // "Fotos" (3) tiene sus propios botones y "Recepción" (4) los suyos.
        if (tabs.animation!.value.round() >= 3) return const SizedBox.shrink();
        return FloatingActionButton(
          tooltip: 'Tomar foto',
          onPressed: () => captureAndEnqueue(
            ref,
            context,
            orderId: order.id,
            status: order.status,
            source: CaptureSource.camera,
          ),
          child: const Icon(Icons.photo_camera),
        );
      },
    );
  }
}
