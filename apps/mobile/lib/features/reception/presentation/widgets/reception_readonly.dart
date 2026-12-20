import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/formatters.dart';
import '../../../../core/ui/notice_banner.dart';
import '../../domain/entities/reception_model.dart';
import 'fuel_gauge.dart';

/// Recepción en solo lectura (firmada, orden cerrada o rol sin permiso de escritura).
class ReceptionReadOnlyView extends StatelessWidget {
  const ReceptionReadOnlyView({
    required this.reception,
    this.notice,
    super.key,
  });

  final Reception reception;

  /// Aviso de por qué es de solo lectura (opcional).
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = reception;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (r.signed) ...[
          const NoticeBanner(
            'Recepción firmada: no se puede modificar. El acta quedó firmada por el cliente. '
            'Para corregir algo hay que registrar el cambio en la orden y en una nota aparte.',
          ),
          _SignedCard(reception: r),
          const SizedBox(height: 16),
        ] else if (notice != null)
          NoticeBanner(notice!),
        _Section('Kilometraje y combustible'),
        Text(
          r.mileage == null
              ? 'Kilometraje: sin registrar'
              : 'Kilometraje: ${formatMileage(r.mileage!)} km',
        ),
        const SizedBox(height: 8),
        FuelGauge(level: r.fuelLevel),
        _Section('Checklist de ingreso'),
        for (final k in ChecklistKey.values)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(k.label),
            subtitle: (r.checklist[k]?.note ?? '').isEmpty
                ? null
                : Text(r.checklist[k]!.note!),
            trailing: Text(
              r.checklist[k]?.state.label ?? 'Sin registrar',
              style: TextStyle(
                color: r.checklist[k] == null
                    ? theme.colorScheme.outline
                    : null,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        _Section('Daños visibles'),
        if (r.damages.isEmpty)
          const Text('Sin daños registrados.')
        else
          for (final d in r.damages)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${d.zone.label}: ${d.type.label}'),
              subtitle: (d.note ?? '').isEmpty ? null : Text(d.note!),
            ),
        _Section('Objetos dentro del vehículo'),
        Text(
          (r.belongings ?? '').isEmpty
              ? 'Sin objetos informados'
              : r.belongings!,
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _SignedCard extends StatefulWidget {
  const _SignedCard({required this.reception});

  final Reception reception;

  @override
  State<_SignedCard> createState() => _SignedCardState();
}

class _SignedCardState extends State<_SignedCard> {
  int _reload = 0;

  @override
  Widget build(BuildContext context) {
    final r = widget.reception;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Acta firmada', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Firmada por: ${r.signedByName ?? '-'}'),
            if (r.signedAt != null)
              Text('Fecha y hora: ${formatDateTime(r.signedAt!)}'),
            if (r.shortHash != null) ...[
              const SizedBox(height: 4),
              Text('Huella del contenido: ${r.shortHash}'),
              Text(
                'Código que identifica el contenido firmado: si el acta se altera después, la huella deja de coincidir.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (r.signatureUrl != null) ...[
              const SizedBox(height: 12),
              Container(
                height: 120,
                width: double.infinity,
                color: Colors.white,
                child: Image.network(
                  r.signatureUrl!,
                  key: ValueKey(_reload),
                  fit: BoxFit.contain,
                  semanticLabel:
                      'Firma manuscrita de ${r.signedByName ?? 'quien firmó'}',
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                  errorBuilder: (context, error, stack) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('No pudimos mostrar la imagen de la firma.'),
                        TextButton(
                          onPressed: () => setState(() => _reload++),
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
