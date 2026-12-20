import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/money.dart';
import '../../domain/logic/estimate_editor_model.dart';
import '../../../../domain/item_kind.dart';

/// Hoja para agregar o editar una línea del presupuesto (en el teléfono, una línea con 6 campos no
/// entra en una fila). Muestra el total de la línea en vivo. Devuelve la línea editada.
Future<EditorItem?> showItemSheet(
  BuildContext context, {
  required EditorItem item,
  required Currency currency,
  required bool isNew,
}) => showModalBottomSheet<EditorItem>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _ItemSheet(item: item, currency: currency, isNew: isNew),
);

class _ItemSheet extends StatefulWidget {
  const _ItemSheet({
    required this.item,
    required this.currency,
    required this.isNew,
  });

  final EditorItem item;
  final Currency currency;
  final bool isNew;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final EditorItem _item = widget.item.copy();
  late final _description = TextEditingController(text: _item.description);
  late final _quantity = TextEditingController(text: _item.quantity);
  late final _price = TextEditingController(text: _item.unitPrice);
  late final _discount = TextEditingController(text: _item.discount);
  bool _submitted = false;

  @override
  void dispose() {
    for (final c in [_description, _quantity, _price, _discount]) {
      c.dispose();
    }
    super.dispose();
  }

  ItemErrors? get _errors =>
      validateEditor(EditorValues(items: [_item])).rows.first;

  void _sync() {
    _item
      ..description = _description.text
      ..quantity = _quantity.text
      ..unitPrice = _price.text
      ..discount = _discount.text;
    setState(() {});
  }

  void _save() {
    _sync();
    setState(() => _submitted = true);
    if (_errors != null) return;
    Navigator.pop(context, _item);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final errors = _submitted ? _errors : null;
    final total = lineTotalOf(_item);
    const decimal = TextInputType.numberWithOptions(decimal: true);
    final decimalFormat = [
      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
    ];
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
              widget.isNew ? 'Agregar línea' : 'Editar línea',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final k in ItemKind.values)
                  ChoiceChip(
                    label: Text(k.label),
                    selected: _item.kind == k,
                    onSelected: (_) => setState(() => _item.kind = k),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _description,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => _sync(),
              decoration: InputDecoration(
                labelText: 'Descripción',
                errorText: errors?.description,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _quantity,
                    keyboardType: decimal,
                    inputFormatters: decimalFormat,
                    onChanged: (_) => _sync(),
                    decoration: InputDecoration(
                      labelText: 'Cantidad',
                      errorText: errors?.quantity,
                      errorMaxLines: 3,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _price,
                    keyboardType: decimal,
                    inputFormatters: decimalFormat,
                    onChanged: (_) => _sync(),
                    decoration: InputDecoration(
                      labelText: 'Precio sin IVA',
                      prefixText: '${widget.currency.symbol} ',
                      errorText: errors?.unitPrice,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _discount,
                    keyboardType: decimal,
                    inputFormatters: decimalFormat,
                    onChanged: (_) => _sync(),
                    decoration: InputDecoration(
                      labelText: 'Descuento (%)',
                      errorText: errors?.discount,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _item.taxRate,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'IVA'),
                    items: [
                      for (final (value, label) in taxRateOptions)
                        DropdownMenuItem(value: value, child: Text(label)),
                    ],
                    onChanged: (v) =>
                        setState(() => _item.taxRate = v ?? _item.taxRate),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              total == null
                  ? 'Total de la línea: completá los datos'
                  : 'Total de la línea: ${formatMoney(total, widget.currency)}',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _save,
              child: Text(widget.isNew ? 'Agregar línea' : 'Guardar línea'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Resumen de una línea para la lista del editor: `2 × $ 1.234,56 · desc. 10 %`.
String itemSummary(EditorItem i, Currency currency) {
  final q = i.quantity.trim().isEmpty ? '?' : i.quantity.trim();
  final p = parseUnitPrice(i.unitPrice);
  final price = p == null
      ? 'sin precio'
      : formatMoney((p * Decimal.fromInt(100)).toBigInt(), currency);
  final d = i.discount.trim();
  return '$q × $price${(d.isEmpty || d == '0') ? '' : ' · desc. $d %'}';
}

/// Total de la línea formateado, o "—" mientras no sea válida.
String lineTotalLabel(EditorItem i, Currency c) {
  final t = lineTotalOf(i);
  return t == null ? '—' : formatMoney(t, c);
}
