import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../../../../core/ui/state_views.dart';
import '../../../../core/ui/status_badge.dart';
import '../../../reception/domain/entities/reception_model.dart'
    show maxMileage;
import '../providers/vehicle_providers.dart';
import '../../domain/entities/vehicle_entities.dart';
import '../../../auth/domain/entities/permissions.dart';

/// Ficha del vehículo: datos, dueño, kilometraje (con registro manual) y órdenes.
class VehicleDetailPage extends ConsumerWidget {
  const VehicleDetailPage({required this.vehicleId, super.key});

  final String vehicleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehicle = ref.watch(vehicleProvider(vehicleId));
    return Scaffold(
      appBar: AppBar(title: const Text('Vehículo')),
      body: vehicle.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          title: 'No pudimos cargar el vehículo',
          message: apiErrorMessage(e),
          onRetry: () => ref.invalidate(vehicleProvider(vehicleId)),
        ),
        data: (v) => RefreshIndicator(
          onRefresh: () async {
            ref
              ..invalidate(vehicleProvider(vehicleId))
              ..invalidate(vehicleReadingsProvider(vehicleId))
              ..invalidate(vehicleOrdersProvider(vehicleId));
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              _InfoCard(vehicle: v),
              const SizedBox(height: 8),
              Can(
                Perm.workOrdersCreate,
                child: FilledButton.icon(
                  onPressed: () => context.push('/orders/new?plate=${v.plate}'),
                  icon: const Icon(Icons.add),
                  label: const Text('Nueva orden'),
                ),
              ),
              _MileageSection(vehicleId: vehicleId),
              _OrdersSection(vehicleId: vehicleId),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.vehicle});

  final Vehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = [
      if (vehicle.vin != null) 'VIN ${vehicle.vin}',
      if (vehicle.engine != null) 'Motor ${vehicle.engine}',
      if (vehicle.fuelType != null) vehicle.fuelType!,
      if (vehicle.color != null) vehicle.color!,
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(vehicle.plate, style: theme.textTheme.headlineSmall),
            if (vehicle.description.isNotEmpty)
              Text(vehicle.description, style: theme.textTheme.titleMedium),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(details.join(' · '), style: theme.textTheme.bodySmall),
            ],
            const Divider(height: 24),
            InkWell(
              onTap: () => context.push('/customers/${vehicle.customerId}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    const Icon(Icons.person_outline),
                    const SizedBox(width: 8),
                    Expanded(child: Text('Dueño: ${vehicle.ownerName}')),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MileageSection extends ConsumerWidget {
  const _MileageSection({required this.vehicleId});

  final String vehicleId;

  Future<void> _register(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final value = await showDialog<int>(
      context: context,
      builder: (_) => const _MileageDialog(),
    );
    if (value == null) return;
    try {
      final r = await ref
          .read(vehiclesRepositoryProvider)
          .addReading(vehicleId, value);
      ref.invalidate(vehicleReadingsProvider(vehicleId));
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            r.decreased
                ? 'Kilometraje guardado. Es menor que la última lectura: revisá que sea correcto.'
                : 'Kilometraje guardado.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final readings = ref.watch(vehicleReadingsProvider(vehicleId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title(context, 'Kilometraje'),
        readings.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(8),
            child: LinearProgressIndicator(),
          ),
          error: (e, _) => Text(apiErrorMessage(e)),
          data: (list) => list.isEmpty
              ? const Text(
                  'Este vehículo todavía no tiene lecturas de kilometraje.',
                )
              : Column(
                  children: [
                    for (final r in list)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${formatMileage(r.value)} km'),
                        subtitle: Text(
                          '${formatDateTime(r.readAt)} · ${r.sourceLabel}',
                        ),
                      ),
                  ],
                ),
        ),
        Can(
          Perm.vehiclesMileageCreate,
          child: OutlinedButton.icon(
            onPressed: () => _register(context, ref),
            icon: const Icon(Icons.speed),
            label: const Text('Registrar kilometraje'),
          ),
        ),
      ],
    );
  }
}

class _MileageDialog extends StatefulWidget {
  const _MileageDialog();

  @override
  State<_MileageDialog> createState() => _MileageDialogState();
}

class _MileageDialogState extends State<_MileageDialog> {
  final _value = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  void _submit() {
    final v = int.tryParse(_value.text.trim());
    if (v == null || v < 0 || v > maxMileage) {
      setState(
        () => _error = 'Ingresá un número entero entre 0 y $maxMileage.',
      );
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Registrar kilometraje'),
    content: TextField(
      controller: _value,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onSubmitted: (_) => _submit(),
      decoration: InputDecoration(
        labelText: 'Kilometraje actual (km)',
        errorText: _error,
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
        child: const Text('Guardar'),
      ),
    ],
  );
}

class _OrdersSection extends ConsumerWidget {
  const _OrdersSection({required this.vehicleId});

  final String vehicleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(vehicleOrdersProvider(vehicleId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title(context, 'Órdenes'),
        orders.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(8),
            child: LinearProgressIndicator(),
          ),
          error: (e, _) => Text(apiErrorMessage(e)),
          data: (list) => list.isEmpty
              ? const Text('Todavía no hay órdenes para este vehículo.')
              : Column(
                  children: [
                    for (final o in list)
                      ListTile(
                        key: ValueKey('vorder-${o.id}'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(formatWorkOrderNumber(o.number)),
                        subtitle: Text(formatDate(o.receivedAt)),
                        trailing: StatusBadge(o.status),
                        onTap: () => context.push('/orders/${o.id}'),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

Widget _title(BuildContext context, String t) => Padding(
  padding: const EdgeInsets.only(top: 24, bottom: 8),
  child: Text(t, style: Theme.of(context).textTheme.titleMedium),
);
