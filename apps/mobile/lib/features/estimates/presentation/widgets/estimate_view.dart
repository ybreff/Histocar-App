import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../../../../domain/money.dart';
import '../../../orders/domain/entities/order_entities.dart';
import '../../../../core/ui/notice_banner.dart';
import '../providers/estimate_controller.dart';
import '../../domain/entities/estimate_entities.dart';
import 'decision_dialog.dart';
import 'estimate_status_chip.dart';
import '../../../../core/utils/idempotency_keys.dart';
import '../../../auth/domain/entities/permissions.dart';

/// Presupuesto en solo lectura (enviado, aprobado, rechazado, reemplazado o vencido).
class EstimateView extends ConsumerStatefulWidget {
  const EstimateView({required this.order, required this.estimate, super.key});

  final WorkOrderDetail order;
  final Estimate estimate;

  @override
  ConsumerState<EstimateView> createState() => _EstimateViewState();
}

class _EstimateViewState extends ConsumerState<EstimateView> {
  final _keys = IdempotencyKeys();
  bool _busy = false;

  EstimateKey get _key => (orderId: widget.order.id, id: widget.estimate.id);

  Future<void> _decide() async {
    final input = await showDecisionDialog(
      context,
      customerName: widget.order.customer.fullName,
    );
    if (input == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      // Misma clave en los reintentos del mismo intento: no se registra dos veces.
      final result = await ref
          .read(estimateDetailProvider(_key).notifier)
          .decide(
            approved: input.approved,
            channel: input.channel,
            name: input.name,
            reason: input.reason,
            idempotencyKey: _keys.keyFor(
              '${_key.id}|${input.approved}|${input.channel.wire}|${input.name}',
            ),
          );
      _keys.renew();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            input.approved && result.copiedItems > 0
                ? 'Respuesta registrada. Los trabajos aprobados ya figuran en la orden.'
                : 'Respuesta registrada',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pdf({required bool share}) async {
    final messenger = ScaffoldMessenger.of(context);
    final e = widget.estimate;
    final service = ref.read(pdfServiceProvider);
    try {
      if (share) {
        await service.shareEstimate(e.id, e.number, e.version);
      } else {
        await service.viewEstimate(e.id, e.number, e.version);
      }
    } catch (err) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            err is StateError
                ? 'No pudimos abrir el PDF. Probá compartirlo o instalá un visor de PDF.'
                : apiErrorMessage(err),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = widget.estimate;
    final canDecide =
        ref.watch(canProvider(Perm.estimatesDecide)) &&
        e.status == EstimateStatus.sent &&
        !widget.order.status.isTerminal;
    final notice = switch (e.status) {
      EstimateStatus.sent => 'Esperando la respuesta del cliente. Si hace falta cambiar algo, creá una versión nueva: reemplaza a esta al enviarla.',
      EstimateStatus.superseded =>
        'Este presupuesto fue reemplazado por una versión más nueva.',
      EstimateStatus.expired => 'Este presupuesto venció sin respuesta. Podés crear una versión nueva a partir de él.',
      _ => null,
    };
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(e.numberLabel, style: theme.textTheme.titleLarge),
            ),
            EstimateStatusChip(e.status),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          [
            'Versión ${e.version}',
            if (e.sentAt != null) 'Enviado el ${formatDate(e.sentAt!)}',
            e.validUntil == null
                ? 'Sin fecha de vencimiento'
                : 'Válido hasta el ${formatDate(e.validUntil!)}',
          ].join(' · '),
          style: theme.textTheme.bodySmall,
        ),
        if (e.shortHash != null)
          Text('Huella: ${e.shortHash}', style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        if (notice != null) NoticeBanner(notice),
        if (e.decision != null)
          _DecisionCard(decision: e.decision!, currency: e.currency),
        _title('Detalle'),
        if (e.items.isEmpty)
          const Text('Este presupuesto no tiene líneas.')
        else
          for (final i in e.items) _ItemTile(item: i, currency: e.currency),
        const SizedBox(height: 12),
        _Totals(
          subtotal: e.subtotal,
          tax: e.taxTotal,
          total: e.total,
          currency: e.currency,
        ),
        if ((e.notes ?? '').isNotEmpty) ...[_title('Notas'), Text(e.notes!)],
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton.icon(
              onPressed: () => _pdf(share: false),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Ver PDF'),
            ),
            OutlinedButton.icon(
              onPressed: () => _pdf(share: true),
              icon: const Icon(Icons.share),
              label: const Text('Compartir PDF'),
            ),
          ],
        ),
        if (canDecide) ...[
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _decide,
            child: _busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Registrar respuesta del cliente'),
          ),
        ],
      ],
    );
  }

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(t, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.currency});

  final EstimateItem item;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final disc = item.discountPct == 0
        ? ''
        : ' · desc. ${formatQuantity(item.discountPct * 100)} %';
    final tax = item.taxRate == 0
        ? 'exento'
        : 'IVA ${(item.taxRate * 100).round()} %';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(item.description),
      subtitle: Text(
        '${item.kind.label} · ${formatQuantity(item.quantity)} × '
        '${formatMoney(centsOf(item.unitPrice), currency)}$disc · $tax',
      ),
      trailing: Text(
        formatMoney(item.lineTotal, currency),
        style: theme.textTheme.titleSmall,
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({
    required this.subtotal,
    required this.tax,
    required this.total,
    required this.currency,
  });

  final BigInt subtotal;
  final BigInt tax;
  final BigInt total;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget row(String l, BigInt v, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l,
              style: bold
                  ? theme.textTheme.titleMedium
                  : theme.textTheme.bodyMedium,
            ),
          ),
          Text(
            formatMoney(v, currency),
            style: bold
                ? theme.textTheme.titleMedium
                : theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            row('Subtotal', subtotal),
            row('IVA', tax),
            const Divider(),
            row('Total', total, bold: true),
          ],
        ),
      ),
    );
  }
}

class _DecisionCard extends StatelessWidget {
  const _DecisionCard({required this.decision, required this.currency});

  final EstimateDecision decision;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: decision.approved
          ? const Color(0xFFDCFCE7)
          : const Color(0xFFFEE2E2),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Respuesta del cliente', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              '${decision.approved ? 'Aprobado' : 'Rechazado'} por ${decision.decidedByName} '
              'el ${formatDateTime(decision.decidedAt)}',
            ),
            Text('Canal: ${decision.channel.label}'),
            if ((decision.reason ?? '').isNotEmpty)
              Text('Motivo: ${decision.reason}'),
            Text(
              'Total aceptado: ${formatMoney(decision.acceptedTotal, decision.acceptedCurrency)}',
            ),
            if (decision.approved)
              const Text('Los trabajos aprobados ya figuran en la orden.'),
          ],
        ),
      ),
    );
  }
}
