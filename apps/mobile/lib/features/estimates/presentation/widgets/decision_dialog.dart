import 'package:material_ui/material_ui.dart';

import '../../domain/entities/estimate_entities.dart';

/// Lo que el personal registra de la respuesta del cliente.
class DecisionInput {
  const DecisionInput({
    required this.approved,
    required this.channel,
    required this.name,
    this.reason,
  });

  final bool approved;
  final DecisionChannel channel;
  final String name;
  final String? reason;
}

/// "Registrar la respuesta del cliente": si respondió en persona o por teléfono. Queda registrado
/// con el usuario y, al aprobar, los trabajos pasan a la orden.
Future<DecisionInput?> showDecisionDialog(
  BuildContext context, {
  required String customerName,
}) => showDialog<DecisionInput>(
  context: context,
  builder: (_) => _DecisionDialog(customerName: customerName),
);

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.customerName});

  final String customerName;

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  bool? _approved;
  DecisionChannel _channel = DecisionChannel.inPerson;
  late final _name = TextEditingController(text: widget.customerName);
  final _reason = TextEditingController();
  bool _submitted = false;

  @override
  void dispose() {
    _name.dispose();
    _reason.dispose();
    super.dispose();
  }

  String? get _nameError {
    final n = _name.text.trim();
    if (n.length < 2 || n.length > 120) {
      return 'Escribí el nombre (mínimo 2 letras).';
    }
    return null;
  }

  String? get _reasonError => _reason.text.trim().length > 1000
      ? 'Usá como máximo 1000 caracteres.'
      : null;

  void _submit() {
    setState(() => _submitted = true);
    if (_approved == null || _nameError != null || _reasonError != null) return;
    Navigator.pop(
      context,
      DecisionInput(
        approved: _approved!,
        channel: _channel,
        name: _name.text.trim(),
        reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Registrar la respuesta del cliente'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Usalo si el cliente respondió en persona o por teléfono. Queda registrado con tu usuario y, al aprobar, los trabajos pasan a la orden.',
            ),
            const SizedBox(height: 16),
            Text('Respuesta', style: theme.textTheme.labelMedium),
            const SizedBox(height: 4),
            SegmentedButton<bool>(
              emptySelectionAllowed: true,
              segments: const [
                ButtonSegment(value: true, label: Text('Aprobó')),
                ButtonSegment(value: false, label: Text('Rechazó')),
              ],
              selected: _approved == null ? {} : {_approved!},
              onSelectionChanged: (s) =>
                  setState(() => _approved = s.isEmpty ? null : s.first),
            ),
            if (_submitted && _approved == null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Elegí si aprobó o rechazó.',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 16),
            Text('Cómo respondió', style: theme.textTheme.labelMedium),
            Wrap(
              spacing: 8,
              children: [
                for (final c in DecisionChannel.staff)
                  ChoiceChip(
                    label: Text(c.label),
                    selected: _channel == c,
                    onSelected: (_) => setState(() => _channel = c),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Nombre de quien respondió',
                errorText: _submitted ? _nameError : null,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Motivo',
                helperText: 'Opcional, sobre todo si rechazó.',
                errorText: _reasonError,
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: _submit,
          child: const Text('Registrar'),
        ),
      ],
    );
  }
}
