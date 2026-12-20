import 'package:material_ui/material_ui.dart';

import '../../domain/entities/reception_draft.dart';
import '../../domain/entities/reception_model.dart';

/// Daños visibles. El diagrama es una vista aérea esquemática (frente arriba): cada zona es un
/// botón grande que abre la hoja para registrar el daño. Interior y ruedas, abajo.
class DamagesSection extends StatelessWidget {
  const DamagesSection({
    required this.draft,
    required this.onUpdate,
    this.errors = const {},
    super.key,
  });

  final ReceptionDraft draft;

  /// Aplica una modificación sobre el borrador ACTUAL.
  final void Function(ReceptionDraft Function(ReceptionDraft)) onUpdate;
  final Map<String, String> errors;

  int _count(DamageZone z) => draft.damages.where((d) => d.zone == z).length;

  Future<void> _add(BuildContext context, DamageZone zone) async {
    if (draft.damages.length >= receptionMaxDamages) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Se admiten hasta $receptionMaxDamages daños.'),
        ),
      );
      return;
    }
    final added = await showModalBottomSheet<Damage>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _DamageSheet(zone: zone),
    );
    if (added == null) return;
    // Sin aviso: la lista de abajo ya muestra el daño y un SnackBar taparía los botones de guardar.
    onUpdate((d) => d.copyWith(damages: [...d.damages, added]));
  }

  Widget _zone(BuildContext context, DamageZone z, {double? height}) {
    final n = _count(z);
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: n == 0
          ? '${z.label}: agregar daño'
          : '${z.label}: agregar daño ($n registrados)',
      child: Material(
        color: n == 0
            ? theme.colorScheme.surfaceContainerHighest
            : theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _add(context, z),
          child: SizedBox(
            height: height ?? 52,
            child: Center(
              child: Text(
                n == 0 ? z.label : '${z.label} ($n)',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tocá una zona del vehículo para registrar un daño. El interior y las ruedas están en los botones de abajo.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Semantics(
          label: 'Diagrama del vehículo visto desde arriba, con el frente hacia arriba',
          child: Column(
            children: [
              _zone(context, DamageZone.front),
              const SizedBox(height: 6),
              SizedBox(
                height: 140,
                child: Row(
                  children: [
                    Expanded(
                      child: _zone(context, DamageZone.left, height: 140),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 2,
                      child: _zone(context, DamageZone.roof, height: 140),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _zone(context, DamageZone.right, height: 140),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              _zone(context, DamageZone.rear),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text('Otras zonas', style: theme.textTheme.labelMedium),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(child: _zone(context, DamageZone.interior)),
            const SizedBox(width: 6),
            Expanded(child: _zone(context, DamageZone.wheels)),
          ],
        ),
        const SizedBox(height: 16),
        Text('Daños registrados', style: theme.textTheme.titleSmall),
        if (errors['damages'] != null)
          Text(
            errors['damages']!,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        if (draft.damages.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Sin daños registrados.'),
          )
        else
          for (var i = 0; i < draft.damages.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${draft.damages[i].zone.label}: ${draft.damages[i].type.label}',
              ),
              subtitle: (draft.damages[i].note ?? '').isEmpty
                  ? null
                  : Text(draft.damages[i].note!),
              trailing: IconButton(
                tooltip:
                    'Quitar el daño: ${draft.damages[i].zone.label}, ${draft.damages[i].type.label}',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => onUpdate(
                  (d) => d.copyWith(
                    damages: [
                      for (var j = 0; j < d.damages.length; j++)
                        if (j != i) d.damages[j],
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _DamageSheet extends StatefulWidget {
  const _DamageSheet({required this.zone});

  final DamageZone zone;

  @override
  State<_DamageSheet> createState() => _DamageSheetState();
}

class _DamageSheetState extends State<_DamageSheet> {
  DamageType _type = DamageType.scratch;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
              'Agregar daño: ${widget.zone.label}',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            const Text(
              'Elegí el tipo de daño y, si hace falta, agregá un detalle.',
            ),
            const SizedBox(height: 12),
            Text('Tipo de daño', style: theme.textTheme.labelMedium),
            Wrap(
              spacing: 8,
              children: [
                for (final t in DamageType.values)
                  ChoiceChip(
                    label: Text(t.label),
                    selected: _type == t,
                    onSelected: (_) => setState(() => _type = t),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLength: receptionMaxNote,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Detalle',
                hintText: 'Ej.: rayón profundo junto a la manija',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                Damage(
                  zone: widget.zone,
                  type: _type,
                  note: _note.text.trim().isEmpty ? null : _note.text.trim(),
                ),
              ),
              child: const Text('Agregar daño'),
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
