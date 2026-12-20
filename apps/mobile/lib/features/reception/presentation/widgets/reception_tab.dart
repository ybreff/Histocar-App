import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../../../../core/ui/state_views.dart';
import '../../../orders/domain/entities/order_entities.dart';
import '../providers/reception_controller.dart';
import 'reception_editor.dart';
import 'reception_readonly.dart';
import '../../../auth/domain/entities/permissions.dart';

/// Pestaña "Recepción": registrar el estado del vehículo al ingreso y pedir la firma del cliente.
/// Editable con `reception.write` mientras la orden esté abierta y el acta sin firmar.
class ReceptionTab extends ConsumerStatefulWidget {
  const ReceptionTab({required this.order, this.onShowPhotos, super.key});

  final WorkOrderDetail order;
  final VoidCallback? onShowPhotos;

  @override
  ConsumerState<ReceptionTab> createState() => _ReceptionTabState();
}

class _ReceptionTabState extends ConsumerState<ReceptionTab>
    with AutomaticKeepAliveClientMixin {
  bool _started = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _checkStoredDraft();
  }

  /// Un borrador guardado en el dispositivo abre el editor directo (no hace falta "Registrar").
  Future<void> _checkStoredDraft() async {
    final identity = ref.read(sessionIdentityProvider);
    if (identity == null) return;
    final stored = await ref
        .read(receptionDraftStoreProvider)
        .load(identity, widget.order.id);
    if (stored != null && mounted) setState(() => _started = true);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final order = widget.order;
    final reception = ref.watch(receptionProvider(order.id));
    final canWrite = ref.watch(canProvider(Perm.receptionWrite));

    return reception.when(
      skipLoadingOnReload: true,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(
        title: 'No pudimos cargar la recepción.',
        message: apiErrorMessage(e),
        onRetry: () => ref.invalidate(receptionProvider(order.id)),
      ),
      data: (r) {
        final closed = order.status.isTerminal;
        if (r.signed) return ReceptionReadOnlyView(reception: r);
        final editable = canWrite && !closed;
        if (!editable) {
          if (!r.exists) {
            return EmptyView(
              title: closed
                  ? 'La orden se cerró sin recepción'
                  : 'Todavía no se registró la recepción',
              description: closed
                  ? 'La orden se cerró sin que se registrara la recepción.'
                  : 'Todavía no se registró la recepción de este vehículo.',
            );
          }
          return ReceptionReadOnlyView(
            reception: r,
            notice: closed
                ? 'La orden está cerrada: la recepción ya no se puede modificar.'
                : 'Tu rol puede ver la recepción pero no modificarla ni pedir la firma.',
          );
        }
        if (!r.exists && !_started) {
          return EmptyView(
            title: 'Todavía no se registró la recepción',
            description: 'Anotá el estado en que llega el vehículo: checklist, combustible, kilometraje, daños y objetos. Después el cliente firma el acta en pantalla.',
            action: FilledButton(
              onPressed: () => setState(() => _started = true),
              child: const Text('Registrar recepción'),
            ),
          );
        }
        return ReceptionEditor(
          order: order,
          reception: r,
          onShowPhotos: widget.onShowPhotos,
        );
      },
    );
  }
}

/// Chip de la cabecera de la orden: recepción pendiente, en borrador o firmada.
class ReceptionChip extends ConsumerWidget {
  const ReceptionChip({required this.orderId, super.key});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canProvider(Perm.receptionRead))) {
      return const SizedBox.shrink();
    }
    final r = ref.watch(receptionProvider(orderId)).value;
    if (r == null) return const SizedBox.shrink();
    final (label, color) = r.signed
        ? ('firmada', const Color(0xFFDCFCE7))
        : r.exists
        ? ('borrador', const Color(0xFFFEF3C7))
        : ('pendiente', const Color(0xFFE2E8F0));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'Recepción: $label',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF14181F),
        ),
      ),
    );
  }
}
