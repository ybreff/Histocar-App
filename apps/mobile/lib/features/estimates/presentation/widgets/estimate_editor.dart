import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/api_error_messages.dart';
import '../../../../domain/money.dart';
import '../../../orders/presentation/providers/order_detail_controller.dart';
import '../../../../core/ui/notice_banner.dart';
import '../providers/estimate_controller.dart';
import '../../domain/logic/estimate_editor_model.dart';
import '../../domain/entities/estimate_entities.dart';
import 'item_sheet.dart';
import '../../../../core/error/api_exception.dart';

/// Editor del borrador de un presupuesto: moneda, vigencia, notas, líneas (cada una se edita en una
/// hoja) y totales en vivo con el mismo cálculo que la API. "Guardar" envía todo con `PUT` y
/// `If-Match`; "Enviar" congela el contenido (solo con el borrador guardado).
class EstimateEditor extends ConsumerStatefulWidget {
  const EstimateEditor({
    required this.orderId,
    required this.estimate,
    this.onDiscarded,
    super.key,
  });

  final String orderId;
  final Estimate estimate;

  /// Se llamó tras eliminar el borrador.
  final VoidCallback? onDiscarded;

  @override
  ConsumerState<EstimateEditor> createState() => _EstimateEditorState();
}

class _EstimateEditorState extends ConsumerState<EstimateEditor> {
  late EditorValues _values;
  late EditorValues _baseline;
  late final TextEditingController _notes;
  bool _showErrors = false;
  bool _saving = false;
  bool _sending = false;
  String? _banner;
  bool _bannerStale = false;

  EstimateKey get _key => (orderId: widget.orderId, id: widget.estimate.id);
  bool get _dirty => !sameEditorContent(_values, _baseline);
  bool get _busy => _saving || _sending;

  @override
  void initState() {
    super.initState();
    _baseline = toEditorValues(widget.estimate);
    _values = _baseline.copy();
    _notes = TextEditingController(text: _values.notes);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDirty());
  }

  @override
  void didUpdateWidget(EstimateEditor old) {
    super.didUpdateWidget(old);
    if (identical(old.estimate, widget.estimate)) return;
    // Sin ediciones locales se toma lo nuevo del servidor; con ediciones se conservan (y la
    // versión nueva queda como línea base para el próximo guardado).
    final fresh = toEditorValues(widget.estimate);
    final untouched = sameEditorContent(_values, _baseline);
    _baseline = fresh;
    if (untouched) {
      _values = fresh.copy();
      _notes.text = _values.notes;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDirty());
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _syncDirty() {
    if (!mounted) return;
    ref
        .read(draftDirtyProvider(widget.orderId).notifier)
        .set('estimate', dirty: _dirty);
  }

  void _changed() {
    setState(() {});
    _syncDirty();
  }

  EditorErrors get _errors => validateEditor(_values);

  Future<void> _editItem(int? index) async {
    final isNew = index == null;
    final result = await showItemSheet(
      context,
      item: isNew ? EditorItem() : _values.items[index],
      currency: _values.currency,
      isNew: isNew,
    );
    if (result == null) return;
    if (isNew) {
      _values.items.add(result);
    } else {
      _values.items[index] = result;
    }
    _changed();
  }

  Future<void> _pickValidUntil() async {
    final now = DateTime.now();
    final current = _values.validUntil.isEmpty
        ? null
        : DateTime.tryParse(_values.validUntil);
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 2)),
      helpText: 'Válido hasta',
    );
    if (picked == null) return;
    String two(int n) => n.toString().padLeft(2, '0');
    _values.validUntil =
        '${picked.year}-${two(picked.month)}-${two(picked.day)}';
    _changed();
  }

  Future<void> _save() async {
    setState(() => _showErrors = true);
    if (_busy || !_errors.isValid) return;
    setState(() {
      _saving = true;
      _banner = null;
    });
    try {
      await ref
          .read(estimateDetailProvider(_key).notifier)
          .save(toUpdateBody(_values));
      if (!mounted) return;
      setState(() {
        _saving = false;
        _showErrors = false;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Borrador guardado')));
    } catch (e) {
      if (!mounted) return;
      final api = asApiException(e);
      final reload =
          api.isPreconditionFailed ||
          const {
            'ESTIMATE_NOT_DRAFT',
            'ESTIMATE_SUPERSEDED',
          }.contains(api.code);
      setState(() {
        _saving = false;
        _bannerStale = reload;
        _banner = api.isPreconditionFailed
            ? 'El presupuesto cambió mientras lo editabas. Recargalo para ver la versión actual: tus cambios se conservan.'
            : apiErrorMessage(api);
      });
    }
  }

  Future<void> _reload() async {
    await ref.read(estimateDetailProvider(_key).notifier).reload();
    if (mounted) setState(() => _banner = null);
  }

  Future<void> _send() async {
    if (_busy || _dirty || _values.items.isEmpty) return;
    final ok = await _confirm(
      title: 'Enviar el presupuesto',
      text: 'Al enviarlo, el contenido queda congelado y el cliente lo ve en su enlace. Para cambiar algo después vas a tener que crear una versión nueva.',
      action: 'Sí, enviar',
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _sending = true;
      _banner = null;
    });
    try {
      final r = await ref.read(estimateDetailProvider(_key).notifier).send();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            r.orderStatusChanged || r.orderNotMovedMessage == null
                ? 'Presupuesto enviado'
                : 'Presupuesto enviado. La orden no cambió de estado: ${r.orderNotMovedMessage}',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        final api = asApiException(e);
        setState(() {
          _bannerStale = api.isPreconditionFailed;
          _banner = api.isPreconditionFailed
              ? 'El presupuesto cambió mientras lo editabas. Recargalo para ver la versión actual.'
              : apiErrorMessage(api);
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _discard() async {
    if (_busy) return;
    final ok = await _confirm(
      title: 'Eliminar el borrador',
      text: 'Se borra el borrador con todas sus líneas. No se puede deshacer.',
      action: 'Sí, eliminar',
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(estimateDetailProvider(_key).notifier).discard();
      ref
          .read(draftDirtyProvider(widget.orderId).notifier)
          .set('estimate', dirty: false);
      messenger.showSnackBar(
        const SnackBar(content: Text('Borrador eliminado')),
      );
      widget.onDiscarded?.call();
    } catch (e) {
      if (mounted) setState(() => _banner = apiErrorMessage(e));
    }
  }

  Future<bool?> _confirm({
    required String title,
    required String text,
    required String action,
  }) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final errors = _errors;
    final totals = liveTotals(_values.items);
    final currency = _values.currency;
    final dirty = _dirty;
    final canSend = !dirty && _values.items.isNotEmpty && !_busy;

    return Column(
      children: [
        Expanded(
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (_banner != null)
                NoticeBanner(
                  _banner!,
                  tone: _bannerStale ? NoticeTone.warning : NoticeTone.error,
                  actionLabel: _bannerStale ? 'Recargar' : null,
                  onAction: _bannerStale ? _reload : null,
                ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${widget.estimate.numberLabel} · versión ${widget.estimate.version}',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const Text('Borrador'),
                ],
              ),
              const SizedBox(height: 12),
              Text('Moneda', style: theme.textTheme.labelMedium),
              const SizedBox(height: 4),
              SegmentedButton<Currency>(
                segments: const [
                  ButtonSegment(
                    value: Currency.uyu,
                    label: Text('Pesos (UYU)'),
                  ),
                  ButtonSegment(
                    value: Currency.usd,
                    label: Text('Dólares (USD)'),
                  ),
                ],
                selected: {currency},
                onSelectionChanged: (s) {
                  _values.currency = s.first;
                  _changed();
                },
              ),
              const SizedBox(height: 16),
              Text('Válido hasta', style: theme.textTheme.labelMedium),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _values.validUntil.isEmpty
                          ? 'Sin fecha de vencimiento'
                          : _formatDay(_values.validUntil),
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: _pickValidUntil,
                    child: const Text('Elegir fecha'),
                  ),
                  if (_values.validUntil.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        _values.validUntil = '';
                        _changed();
                      },
                      child: const Text('Quitar'),
                    ),
                ],
              ),
              Text(
                'Opcional. Pasada esa fecha el cliente ya no lo puede aprobar.',
                style: theme.textTheme.bodySmall,
              ),
              if (errors.validUntil != null)
                Text(
                  errors.validUntil!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              const SizedBox(height: 16),
              TextField(
                controller: _notes,
                minLines: 2,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (v) {
                  _values.notes = v;
                  _changed();
                },
                decoration: InputDecoration(
                  labelText: 'Notas para el cliente',
                  helperText: 'Las ve el cliente en el presupuesto.',
                  errorText: errors.notes,
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 20),
              Text('Trabajos y repuestos', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (_values.items.isEmpty)
                const Text('Todavía no agregaste ninguna línea.'),
              for (var i = 0; i < _values.items.length; i++)
                _ItemCard(
                  key: ValueKey(_values.items[i].key),
                  index: i,
                  item: _values.items[i],
                  currency: currency,
                  error: _showErrors ? errors.rows[i] : null,
                  onTap: () => _editItem(i),
                  onRemove: () {
                    _values.items.removeAt(i);
                    _changed();
                  },
                ),
              if (errors.items != null)
                Text(
                  errors.items!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              OutlinedButton.icon(
                onPressed: _values.items.length >= maxEstimateItems
                    ? null
                    : () => _editItem(null),
                icon: const Icon(Icons.add),
                label: const Text('Agregar línea'),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: totals == null
                      ? Text(
                          'Hay un importe fuera de rango. Revisá las cantidades y los precios.',
                          style: TextStyle(color: theme.colorScheme.error),
                        )
                      : Column(
                          children: [
                            _TotalRow(
                              'Subtotal',
                              formatMoney(totals.subtotal, currency),
                            ),
                            _TotalRow(
                              'IVA',
                              formatMoney(totals.taxTotal, currency),
                            ),
                            const Divider(),
                            _TotalRow(
                              'Total',
                              formatMoney(totals.total, currency),
                              bold: true,
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
        Material(
          elevation: 8,
          color: theme.colorScheme.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (dirty)
                    Text(
                      'Guardá los cambios antes de enviar el presupuesto.',
                      style: theme.textTheme.bodySmall,
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: (dirty && !_busy) ? _save : null,
                          child: _saving
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  dirty ? 'Guardar borrador' : 'Sin cambios',
                                ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(44),
                          ),
                          onPressed: canSend ? _send : null,
                          child: _sending
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Enviar al cliente'),
                        ),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: _busy ? null : _discard,
                    child: Text(
                      'Eliminar borrador',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _formatDay(String day) {
    final p = day.split('-');
    return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : day;
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.index,
    required this.item,
    required this.currency,
    required this.error,
    required this.onTap,
    required this.onRemove,
    super.key,
  });

  final int index;
  final EditorItem item;
  final Currency currency;
  final ItemErrors? error;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final err = error == null
        ? null
        : [
            error!.description,
            error!.quantity,
            error!.unitPrice,
            error!.discount,
          ].whereType<String>().join(' ');
    return Card(
      shape: err == null
          ? null
          : RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: theme.colorScheme.error),
            ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.description.trim().isEmpty
                          ? 'Línea ${index + 1} (sin descripción)'
                          : item.description,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      '${item.kind.label} · ${itemSummary(item, currency)}',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (err != null)
                      Text(
                        err,
                        style: TextStyle(
                          color: theme.colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                lineTotalLabel(item, currency),
                style: theme.textTheme.titleSmall,
              ),
              IconButton(
                tooltip: 'Quitar la línea ${index + 1}',
                icon: const Icon(Icons.delete_outline),
                onPressed: onRemove,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
