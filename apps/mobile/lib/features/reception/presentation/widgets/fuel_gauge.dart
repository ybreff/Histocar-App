import 'package:material_ui/material_ui.dart';

import '../../domain/entities/reception_model.dart';

/// Medidor de combustible en octavos (0 = vacío, 8 = lleno). Con [onChanged] es editable: se toca
/// una celda o un nivel rápido; "Quitar" deja el valor sin informar.
class FuelGauge extends StatelessWidget {
  const FuelGauge({required this.level, this.onChanged, super.key});

  final int? level;
  final ValueChanged<int?>? onChanged;

  static const _presets = [
    (0, 'Vacío'),
    (2, '1/4'),
    (4, '1/2'),
    (6, '3/4'),
    (8, 'Lleno'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editable = onChanged != null;
    final value = level == null
        ? 'Sin indicar'
        : '$level de $receptionMaxFuelLevel';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: 'Medidor de combustible',
          value: value,
          child: Row(
            children: [
              for (var i = 0; i < receptionMaxFuelLevel; i++)
                Expanded(
                  child: GestureDetector(
                    onTap: editable ? () => onChanged!(i + 1) : null,
                    child: Container(
                      height: 36,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: (level != null && i < level!)
                            ? theme.colorScheme.primary
                            : theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(value, style: theme.textTheme.bodyMedium),
        if (editable) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final (lvl, label) in _presets)
                ChoiceChip(
                  label: Text(label),
                  selected: level == lvl,
                  onSelected: (_) => onChanged!(lvl),
                ),
              if (level != null)
                ActionChip(
                  label: const Text('Quitar'),
                  onPressed: () => onChanged!(null),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
