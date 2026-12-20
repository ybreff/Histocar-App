import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../../../../core/ui/state_views.dart';
import '../../../inventory/domain/entities/part.dart';
import '../../../inventory/presentation/providers/parts_providers.dart';
import '../../../inventory/presentation/widgets/part_picker_sheet.dart';
import '../../domain/logic/items_edit.dart';
import '../providers/order_detail_controller.dart';
import '../../domain/entities/order_entities.dart';
import '../../../../core/ui/notice_banner.dart';
import '../../../../domain/item_kind.dart';
import '../../../../domain/money.dart';
import '../../../auth/domain/entities/permissions.dart';
import '../../../../core/error/api_exception.dart';

const _taxOptions = [('0.22', '22 %'), ('0.1', '10 %'), ('0', 'Exento (0 %)')];

/// Trabajos de la orden (mano de obra, repuestos, otros). Editable con `work_orders.edit_items`
/// mientras la orden esté abierta. El guardado es un reemplazo total: ante un 412, "Recargar"
/// descarta lo editado (si no, se pisarían los cambios de la otra persona).
///
/// - Con `work_orders.prices` (recepción y superiores) cada ítem lleva precio sin IVA, descuento e
///   IVA, y la orden muestra moneda y totales. El mecánico no recibe dinero.
/// - Con el módulo de inventario y `inventory.read`, los ítems de repuesto se eligen del catálogo.
/// - Lo que viene de un presupuesto aprobado es de solo lectura: solo se marca como hecho.
class ItemsTab extends ConsumerStatefulWidget {
  const ItemsTab({required this.order, super.key});

  final WorkOrderDetail order;

  @override
  ConsumerState<ItemsTab> createState() => _ItemsTabState();
}

class _ItemsTabState extends ConsumerState<ItemsTab>
    with AutomaticKeepAliveClientMixin {
  late List<EditableItem> _rows;
  late Currency _currency;
  bool _saving = false;
  bool _showErrors = false;
  String? _banner;
  bool _bannerStale = false;

  @override
  bool get wantKeepAlive => true;

  bool get _showPrices => ref.read(canProvider(Perm.workOrdersPrices));

  bool get _canPickParts {
    final me = ref.read(meProvider);
    return me != null &&
        me.moduleEnabled(ModuleKeys.inventory) &&
        me.can(Perm.inventoryRead);
  }

  @override
  void initState() {
    super.initState();
    _rows = [for (final i in widget.order.items) EditableItem.fromItem(i)];
    _currency = widget.order.currency ?? Currency.uyu;
  }

  @override
  void didUpdateWidget(ItemsTab old) {
    super.didUpdateWidget(old);
    if (identical(old.order, widget.order)) return;
    // Sin ediciones locales, se toma lo nuevo del servidor; con ediciones se conservan.
    if (!_dirty(old.order)) _resetFromServer();
  }

  bool _dirty([WorkOrderDetail? base]) {
    final order = base ?? widget.order;
    final withPrices = _showPrices;
    return itemsChanged(order.items, _rows, withPrices: withPrices) ||
        (withPrices && _currency != (order.currency ?? Currency.uyu));
  }

  void _resetFromServer() {
    _rows = [for (final i in widget.order.items) EditableItem.fromItem(i)];
    _currency = widget.order.currency ?? Currency.uyu;
    _showErrors = false;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDirty());
  }

  void _syncDirty() {
    if (!mounted) return;
    ref
        .read(draftDirtyProvider(widget.order.id).notifier)
        .set('items', dirty: _dirty());
  }

  void _changed() {
    setState(() {});
    _syncDirty();
  }

  Future<void> _save() async {
    if (_saving) return;
    final withPrices = _showPrices;
    if (!itemsAreValid(_rows, withPrices: withPrices)) {
      setState(() => _showErrors = true);
      return;
    }
    setState(() {
      _saving = true;
      _banner = null;
    });
    try {
      await ref
          .read(orderDetailProvider(widget.order.id).notifier)
          .saveItems(
            itemsPayload(
              _rows,
              original: widget.order.items,
              withPrices: withPrices,
              canPickParts: _canPickParts,
            ),
            currency: withPrices ? _currency : null,
          );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _showErrors = false;
      });
      _resetFromServer();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Trabajos guardados.')));
    } catch (e) {
      if (!mounted) return;
      final api = asApiException(e);
      setState(() {
        _saving = false;
        _bannerStale =
            api.isPreconditionFailed ||
            api.code == 'INVALID_ITEM' ||
            api.code == 'WORK_ORDER_CLOSED' ||
            api.code == 'ORDER_ITEM_LOCKED';
        _banner = _bannerStale && api.isPreconditionFailed
            ? 'La orden cambió mientras la editabas. Recargá para ver los trabajos actuales: '
                  'se descartan tus cambios para no pisar los de la otra persona.'
            : apiErrorMessage(e);
      });
    }
  }

  Future<void> _reloadDiscarding() async {
    await ref.read(orderDetailProvider(widget.order.id).notifier).reload();
    if (!mounted) return;
    setState(() {
      _banner = null;
      _resetFromServer();
    });
  }

  void _discard() {
    setState(() {
      _banner = null;
      _resetFromServer();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final order = widget.order;
    final canEdit =
        ref.watch(canProvider(Perm.workOrdersEditItems)) &&
        !order.status.isTerminal;
    final showPrices = ref.watch(canProvider(Perm.workOrdersPrices));
    final me = ref.watch(meProvider);
    final canPickParts =
        me != null &&
        me.moduleEnabled(ModuleKeys.inventory) &&
        me.can(Perm.inventoryRead);
    final consuming = order.status.consumesStock;
    final stockPending =
        consuming && order.items.any((i) => i.partId != null && !i.stockIssued);
    if (!canEdit) {
      return _readOnly(showPrices: showPrices, stockPending: stockPending);
    }

    final validation = validateItems(_rows, withPrices: showPrices);
    final dirty = _dirty();
    final pricedOnServer = (order.pricing?.pricedItems ?? 0) > 0;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        if (_banner != null)
          NoticeBanner(
            _banner!,
            tone: _bannerStale ? NoticeTone.warning : NoticeTone.error,
            actionLabel: _bannerStale ? 'Recargar' : null,
            onAction: _bannerStale ? _reloadDiscarding : null,
          ),
        if (stockPending)
          const NoticeBanner(_stockPendingText, tone: NoticeTone.warning),
        if (showPrices)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: pricedOnServer
                ? Text(
                    'Moneda: ${_currency.label}',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                : DropdownButtonFormField<Currency>(
                    initialValue: _currency,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Moneda'),
                    items: [
                      for (final c in Currency.values)
                        DropdownMenuItem(value: c, child: Text(c.label)),
                    ],
                    onChanged: (c) {
                      if (c == null) return;
                      _currency = c;
                      _changed();
                    },
                  ),
          ),
        if (_rows.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'Todavía no hay trabajos. Agregá la mano de obra y los repuestos de la orden.',
              textAlign: TextAlign.center,
            ),
          ),
        for (var i = 0; i < _rows.length; i++)
          if (_rows[i].fromEstimate)
            _LockedRow(
              key: ValueKey(_rows[i].key),
              item: _rows[i],
              currency: _currency,
              showPrices: showPrices,
              consuming: consuming,
              onChanged: _changed,
            )
          else
            _ItemRow(
              key: ValueKey(_rows[i].key),
              item: _rows[i],
              error: _showErrors ? validation.rows[i] : null,
              currency: _currency,
              showPrices: showPrices,
              canPickParts: canPickParts,
              consuming: consuming,
              onChanged: _changed,
              onRemove: () {
                _rows.removeAt(i);
                _changed();
              },
            ),
        if (validation.general != null && _showErrors)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              validation.general!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (showPrices)
          _TotalsCard(
            totals: itemsLiveTotals(_rows),
            currency: _currency,
            unpriced: unpricedCount(_rows),
          ),
        OutlinedButton.icon(
          onPressed: _rows.length >= maxItems
              ? null
              : () {
                  _rows.add(EditableItem());
                  _changed();
                },
          icon: const Icon(Icons.add),
          label: const Text('Agregar trabajo'),
        ),
        if (canPickParts) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _rows.length >= maxItems
                ? null
                : () {
                    _rows.add(EditableItem(kind: ItemKind.part));
                    _changed();
                  },
            icon: const Icon(Icons.inventory_2_outlined),
            label: const Text('Agregar repuesto del inventario'),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: (dirty && !_saving) ? _save : null,
          child: _saving
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(dirty ? 'Guardar trabajos' : 'Sin cambios'),
        ),
        if (dirty)
          TextButton(
            onPressed: _saving ? null : _discard,
            child: const Text('Descartar cambios'),
          ),
      ],
    );
  }

  Widget _readOnly({required bool showPrices, required bool stockPending}) {
    final order = widget.order;
    final items = order.items;
    if (items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(
            height: 300,
            child: EmptyView(
              title: 'Todavía no hay trabajos',
              description:
                  'Acá vas a ver la mano de obra y los repuestos de la orden.',
            ),
          ),
        ],
      );
    }
    final currency = order.currency ?? Currency.uyu;
    final pricing = order.pricing;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(8),
      children: [
        if (stockPending)
          const NoticeBanner(_stockPendingText, tone: NoticeTone.warning),
        for (final item in items) ...[
          _ReadOnlyLine(
            item: item,
            currency: currency,
            showPrices: showPrices,
            consuming: order.status.consumesStock,
          ),
          const Divider(height: 1),
        ],
        if (showPrices && pricing != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _TotalsCard(
              totals: null,
              fixed: pricing,
              currency: pricing.currency,
              unpriced: pricing.unpricedItems,
            ),
          ),
      ],
    );
  }
}

const _stockPendingText =
    'Hay repuestos del inventario que no se descontaron del stock (el módulo estaba apagado '
    'cuando la orden entró en reparación). Se descuentan en el próximo cambio de estado, con el '
    'módulo encendido.';

String _money(num amount, Currency currency) =>
    formatMoney(centsFromAmount(amount), currency);

/// Subtotal, IVA y total de los ítems con precio. Los ítems sin precio no suman: se avisa cuántos
/// son para que no se lea el total como el de toda la orden.
class _TotalsCard extends StatelessWidget {
  const _TotalsCard({
    required this.totals,
    required this.currency,
    required this.unpriced,
    this.fixed,
  });

  /// Totales calculados en vivo (`null` = algún importe no cabe). Ignorado si hay [fixed].
  final EstimateTotals? totals;

  /// Totales que informó el servidor (orden de solo lectura).
  final OrderPricing? fixed;
  final Currency currency;
  final int unpriced;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = fixed != null
        ? (
            subtotal: _money(fixed!.subtotal, currency),
            tax: _money(fixed!.taxTotal, currency),
            total: _money(fixed!.total, currency),
          )
        : totals == null
        ? null
        : (
            subtotal: formatMoney(totals!.subtotal, currency),
            tax: formatMoney(totals!.taxTotal, currency),
            total: formatMoney(totals!.total, currency),
          );
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (rows == null)
              Text(
                'Hay un importe fuera de rango. Revisá las cantidades y los precios.',
                style: TextStyle(color: theme.colorScheme.error),
              )
            else ...[
              _TotalRow('Subtotal', rows.subtotal),
              _TotalRow('IVA', rows.tax),
              const Divider(),
              _TotalRow('Total', rows.total, bold: true),
            ],
            if (unpriced > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Ítems sin precio, que no suman: $unpriced.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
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
        ? const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}

/// Estado del stock de un ítem con repuesto: ya descontado, falta descontarlo o se descontará.
class _IssueLabel extends StatelessWidget {
  const _IssueLabel({required this.issued, required this.consuming});

  final bool issued;
  final bool consuming;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (text, color) = issued
        ? ('Descontado del stock', Colors.green.shade700)
        : consuming
        ? ('Sin descontar del stock', scheme.error)
        : ('Se descuenta al pasar a reparación', scheme.onSurfaceVariant);
    return Text(text, style: TextStyle(fontSize: 12, color: color));
  }
}

/// `2 lt`: la cantidad con la unidad del repuesto (solo la cantidad mientras no se conoce).
class _QuantityText extends ConsumerWidget {
  const _QuantityText({
    required this.partId,
    required this.quantity,
    this.prefix = '',
  });

  final String? partId;
  final num quantity;

  /// Texto antes de la cantidad (`Mano de obra · `).
  final String prefix;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = partId == null
        ? null
        : ref.watch(partProvider(partId!)).value?.unit;
    return Text(
      '${prefix}Cantidad ${formatQuantity(quantity)}${unit == null ? '' : ' $unit'}',
    );
  }
}

/// Línea de solo lectura (orden cerrada o sin permiso de edición).
class _ReadOnlyLine extends StatelessWidget {
  const _ReadOnlyLine({
    required this.item,
    required this.currency,
    required this.showPrices,
    required this.consuming,
  });

  final WorkOrderItem item;
  final Currency currency;
  final bool showPrices;
  final bool consuming;

  @override
  Widget build(BuildContext context) {
    final total = showPrices && item.lineTotal != null
        ? _money(item.lineTotal!, currency)
        : null;
    return ListTile(
      leading: Icon(
        item.done ? Icons.check_circle : Icons.radio_button_unchecked,
        color: item.done ? Colors.green.shade700 : null,
        semanticLabel: item.done ? 'Hecho' : 'Pendiente',
      ),
      title: Text(item.description),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _QuantityText(
            partId: item.partId,
            quantity: item.quantity,
            prefix: '${item.kind.label} · ',
          ),
          if (item.fromEstimate) const Text('Del presupuesto aprobado'),
          if (item.partId != null)
            _IssueLabel(issued: item.stockIssued, consuming: consuming),
        ],
      ),
      trailing: total == null
          ? null
          : Text(total, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}

/// Ítem que aceptó el cliente en un presupuesto: sin campos, solo se marca el avance.
class _LockedRow extends StatelessWidget {
  const _LockedRow({
    required this.item,
    required this.currency,
    required this.showPrices,
    required this.consuming,
    required this.onChanged,
    super.key,
  });

  final EditableItem item;
  final Currency currency;
  final bool showPrices;
  final bool consuming;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qty = parseQuantity(item.quantityText);
    final total = showPrices ? itemLineTotal(item) : null;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    item.description,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (total != null)
                  Text(
                    formatMoney(total, currency),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Del presupuesto aprobado · solo se marca como hecho',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            _QuantityText(
              partId: item.partId,
              quantity: qty == null ? 0 : double.parse(qty.toString()),
            ),
            if (item.partId != null)
              _IssueLabel(issued: item.stockIssued, consuming: consuming),
            Align(
              alignment: Alignment.centerLeft,
              child: StatefulBuilder(
                builder: (context, setState) => FilterChip(
                  label: const Text('Hecho'),
                  selected: item.done,
                  onSelected: (v) {
                    setState(() => item.done = v);
                    onChanged();
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemRow extends ConsumerStatefulWidget {
  const _ItemRow({
    required this.item,
    required this.error,
    required this.currency,
    required this.showPrices,
    required this.canPickParts,
    required this.consuming,
    required this.onChanged,
    required this.onRemove,
    super.key,
  });

  final EditableItem item;
  final ItemError? error;
  final Currency currency;
  final bool showPrices;
  final bool canPickParts;
  final bool consuming;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  ConsumerState<_ItemRow> createState() => _ItemRowState();
}

class _ItemRowState extends ConsumerState<_ItemRow> {
  late final TextEditingController _description = TextEditingController(
    text: widget.item.description,
  );
  late final TextEditingController _quantity = TextEditingController(
    text: widget.item.quantityText,
  );
  late final TextEditingController _price = TextEditingController(
    text: widget.item.unitPriceText,
  );
  late final TextEditingController _discount = TextEditingController(
    text: widget.item.discountText,
  );

  @override
  void dispose() {
    _description.dispose();
    _quantity.dispose();
    _price.dispose();
    _discount.dispose();
    super.dispose();
  }

  bool get _isPart => widget.canPickParts && widget.item.kind == ItemKind.part;

  Future<void> _pick() async {
    final part = await pickPart(context);
    if (part == null || !mounted) return;
    final item = widget.item;
    setState(() {
      item.partId = part.id;
      // Elegir un repuesto es explícito: precarga su nombre, el precio por unidad y el IVA.
      item.description = part.name;
      _description.text = part.name;
      if (widget.showPrices && part.salePrice != null) {
        item.unitPriceText = _priceText(part.salePrice!);
        item.taxRateText = _taxText(part.taxRate);
        _price.text = item.unitPriceText;
      }
    });
    widget.onChanged();
  }

  void _clearPart() {
    setState(() => widget.item.partId = null);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final total = widget.showPrices ? itemLineTotal(item) : null;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isPart)
              _PartSection(
                item: item,
                consuming: widget.consuming,
                onPick: _pick,
                onClear: _clearPart,
              ),
            TextField(
              controller: _description,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Descripción',
                errorText: widget.error?.description,
              ),
              onChanged: (v) {
                item.description = v;
                widget.onChanged();
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 150,
                  child: DropdownButtonFormField<ItemKind>(
                    initialValue: item.kind,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Tipo'),
                    items: [
                      for (final k in ItemKind.values)
                        DropdownMenuItem(value: k, child: Text(k.label)),
                    ],
                    onChanged: (k) {
                      if (k == null) return;
                      setState(() => item.kind = k);
                      widget.onChanged();
                    },
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _quantity,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Cantidad',
                      suffixText: _isPart && item.partId != null
                          ? ref.watch(partProvider(item.partId!)).value?.unit
                          : null,
                      errorText: widget.error?.quantity == null
                          ? null
                          : 'Inválida',
                      errorMaxLines: 2,
                    ),
                    onChanged: (v) {
                      item.quantityText = v;
                      widget.onChanged();
                    },
                  ),
                ),
                FilterChip(
                  label: const Text('Hecho'),
                  selected: item.done,
                  onSelected: (v) {
                    setState(() => item.done = v);
                    widget.onChanged();
                  },
                ),
                IconButton(
                  tooltip: 'Quitar trabajo',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: widget.onRemove,
                ),
              ],
            ),
            if (widget.error?.quantity != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  widget.error!.quantity!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ),
            if (widget.showPrices) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.start,
                children: [
                  SizedBox(
                    width: 150,
                    child: TextField(
                      controller: _price,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      decoration: InputDecoration(
                        labelText: 'Precio sin IVA',
                        helperText: 'Vacío = sin precio',
                        prefixText: '${widget.currency.symbol} ',
                        errorText: widget.error?.unitPrice,
                        errorMaxLines: 2,
                      ),
                      onChanged: (v) {
                        setState(() => item.unitPriceText = v);
                        widget.onChanged();
                      },
                    ),
                  ),
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: _discount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      decoration: InputDecoration(
                        labelText: 'Descuento (%)',
                        errorText: widget.error?.discount,
                        errorMaxLines: 2,
                      ),
                      onChanged: (v) {
                        setState(() => item.discountText = v);
                        widget.onChanged();
                      },
                    ),
                  ),
                  SizedBox(
                    width: 140,
                    child: DropdownButtonFormField<String>(
                      initialValue: item.taxRateText,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'IVA'),
                      items: [
                        for (final (value, label) in _taxOptions)
                          DropdownMenuItem(value: value, child: Text(label)),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => item.taxRateText = v);
                        widget.onChanged();
                      },
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total de la línea'),
                    Text(
                      total == null ? '—' : formatMoney(total, widget.currency),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _priceText(num value) {
  final s = value.toString();
  final t = s.contains('.')
      ? s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : s;
  return t.replaceAll('.', ',');
}

String _taxText(num? rate) {
  if (rate == null) return '0.22';
  if (rate == 0) return '0';
  return rate == 0.1 ? '0.1' : '0.22';
}

/// Repuesto del inventario de una fila: botón para elegirlo o, ya elegido, su código, cuánto hay,
/// cuánto falta y si el stock ya se descontó.
class _PartSection extends ConsumerWidget {
  const _PartSection({
    required this.item,
    required this.consuming,
    required this.onPick,
    required this.onClear,
  });

  final EditableItem item;
  final bool consuming;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final partId = item.partId;
    if (partId == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: OutlinedButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.inventory_2_outlined),
          label: const Text('Elegir repuesto del inventario'),
        ),
      );
    }
    final part = ref.watch(partProvider(partId));
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: part.when(
        loading: () => const Text('Cargando repuesto…'),
        error: (_, _) => _missing(onClear),
        data: (Part? p) {
          if (p == null) return _missing(onClear);
          final qty = parseQuantity(item.quantityText);
          final asked = qty == null ? null : double.parse(qty.toString());
          final short = !item.stockIssued && asked != null && asked > p.onHand;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Repuesto ${p.code} · En stock: ${formatQuantity(p.onHand)} ${p.unit}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (short)
                Text(
                  'Faltan ${formatQuantity(asked - (p.onHand < 0 ? 0 : p.onHand))} ${p.unit}',
                  style: TextStyle(fontSize: 12, color: scheme.error),
                ),
              _IssueLabel(issued: item.stockIssued, consuming: consuming),
              Text(
                'El precio es por ${p.unit}; el total se calcula con la cantidad.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Row(
                children: [
                  TextButton(onPressed: onPick, child: const Text('Cambiar')),
                  TextButton(
                    onPressed: onClear,
                    child: const Text('Quitar repuesto'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _missing(VoidCallback onClear) => Row(
    children: [
      const Expanded(child: Text('No encontramos el repuesto.')),
      TextButton(onPressed: onClear, child: const Text('Quitar')),
    ],
  );
}
