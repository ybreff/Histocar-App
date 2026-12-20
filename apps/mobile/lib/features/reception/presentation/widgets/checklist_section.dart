import 'package:material_ui/material_ui.dart';

import '../../domain/entities/reception_draft.dart';
import '../../domain/entities/reception_model.dart';

/// Checklist de ingreso de 15 ítems. Se toca el estado de cada uno (tocar de nuevo lo deja "sin
/// registrar"); lo no revisado se imprime como "Sin registrar".
class ChecklistSection extends StatelessWidget {
  const ChecklistSection({
    required this.draft,
    required this.onUpdate,
    this.errors = const {},
    super.key,
  });

  final ReceptionDraft draft;

  /// Aplica una modificación sobre el borrador ACTUAL (no sobre el de la última construcción):
  /// dos eventos dentro del mismo frame no se pisan.
  final void Function(ReceptionDraft Function(ReceptionDraft)) onUpdate;
  final Map<String, String> errors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tocá el estado de cada ítem. Lo que no revises queda como "Sin registrar".',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(
                '${draft.reviewedCount} de ${ChecklistKey.values.length} revisados',
              ),
            ),
            TextButton(
              onPressed: draft.reviewedCount == ChecklistKey.values.length
                  ? null
                  : () => onUpdate((d) => d.markPendingOk()),
              child: const Text('Marcar lo pendiente como Bien'),
            ),
          ],
        ),
        for (final key in ChecklistKey.values)
          _ItemRow(
            key: ValueKey('check-${key.wire}'),
            itemKey: key,
            entry: draft.checklist[key],
            error: errors['note:${key.wire}'],
            onState: (s) => onUpdate((d) => d.withState(key, s)),
            onNote: (n) => onUpdate((d) => d.withNote(key, n)),
          ),
      ],
    );
  }
}

class _ItemRow extends StatefulWidget {
  const _ItemRow({
    required this.itemKey,
    required this.entry,
    required this.error,
    required this.onState,
    required this.onNote,
    super.key,
  });

  final ChecklistKey itemKey;
  final ChecklistEntry? entry;
  final String? error;
  final ValueChanged<ChecklistState?> onState;
  final ValueChanged<String> onNote;

  @override
  State<_ItemRow> createState() => _ItemRowState();
}

class _ItemRowState extends State<_ItemRow> {
  late final TextEditingController _note = TextEditingController(
    text: widget.entry?.note ?? '',
  );

  @override
  void didUpdateWidget(_ItemRow old) {
    super.didUpdateWidget(old);
    // Si el borrador cambió desde afuera (fusión, descartar), se refleja en el campo.
    final incoming = widget.entry?.note ?? '';
    if (incoming != _note.text && widget.entry?.note != old.entry?.note) {
      _note.text = incoming;
    }
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.itemKey.label, style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final s in ChecklistState.values)
                  ChoiceChip(
                    label: Text(s.label),
                    selected: entry?.state == s,
                    onSelected: (_) =>
                        widget.onState(entry?.state == s ? null : s),
                  ),
              ],
            ),
            if (entry != null) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _note,
                maxLines: 2,
                minLines: 1,
                onChanged: widget.onNote,
                decoration: InputDecoration(
                  labelText: 'Nota sobre ${widget.itemKey.label}',
                  hintText: 'Qué pasa con este ítem',
                  errorText: widget.error,
                  isDense: true,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
