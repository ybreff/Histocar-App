import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../../core/ui/contact_actions.dart';
import '../../../../core/ui/state_views.dart';
import '../../../../core/ui/status_badge.dart';
import '../../../vehicles/presentation/providers/vehicle_providers.dart';

/// Ficha del cliente: contacto (llamar / WhatsApp), vehículos y órdenes recientes.
class CustomerDetailPage extends ConsumerWidget {
  const CustomerDetailPage({required this.customerId, super.key});

  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customer = ref.watch(customerProvider(customerId));
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Cliente')),
      body: customer.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          title: 'No pudimos cargar el cliente',
          message: apiErrorMessage(e),
          onRetry: () => ref.invalidate(customerProvider(customerId)),
        ),
        data: (c) => RefreshIndicator(
          onRefresh: () async {
            ref
              ..invalidate(customerProvider(customerId))
              ..invalidate(customerVehiclesProvider(customerId))
              ..invalidate(customerOrdersProvider(customerId));
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.fullName, style: theme.textTheme.headlineSmall),
                      if (c.kind == 'COMPANY')
                        Text('Empresa', style: theme.textTheme.bodySmall),
                      if (c.documentId != null)
                        Text('Documento: ${c.documentId}'),
                      if (c.email != null) Text(c.email!),
                      if (c.phone != null)
                        Row(
                          children: [
                            Expanded(child: Text(c.phone!)),
                            IconButton(
                              tooltip: 'Llamar',
                              icon: const Icon(Icons.call_outlined),
                              onPressed: () => callPhone(c.phone!),
                            ),
                            IconButton(
                              tooltip: 'WhatsApp',
                              icon: const Icon(Icons.chat_outlined),
                              onPressed: () => openWhatsApp(c.phone!),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              _title(context, 'Vehículos'),
              ref
                  .watch(customerVehiclesProvider(customerId))
                  .when(
                    loading: () => const LinearProgressIndicator(),
                    error: (e, _) => Text(apiErrorMessage(e)),
                    data: (list) => list.isEmpty
                        ? const Text('Este cliente no tiene vehículos.')
                        : Column(
                            children: [
                              for (final v in list)
                                ListTile(
                                  key: ValueKey('cveh-${v.id}'),
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(
                                    Icons.directions_car_outlined,
                                  ),
                                  title: Text(
                                    v.description.isEmpty
                                        ? v.plate
                                        : '${v.plate} · ${v.description}',
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () =>
                                      context.push('/vehicles/${v.id}'),
                                ),
                            ],
                          ),
                  ),
              _title(context, 'Órdenes recientes'),
              ref
                  .watch(customerOrdersProvider(customerId))
                  .when(
                    loading: () => const LinearProgressIndicator(),
                    error: (e, _) => Text(apiErrorMessage(e)),
                    data: (list) => list.isEmpty
                        ? const Text('Todavía no hay órdenes.')
                        : Column(
                            children: [
                              for (final o in list)
                                ListTile(
                                  key: ValueKey('corder-${o.id}'),
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    '${formatWorkOrderNumber(o.number)} · ${o.vehicle.plate}',
                                  ),
                                  subtitle: Text(formatDate(o.receivedAt)),
                                  trailing: StatusBadge(o.status),
                                  onTap: () => context.push('/orders/${o.id}'),
                                ),
                            ],
                          ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _title(BuildContext context, String t) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(t, style: Theme.of(context).textTheme.titleMedium),
  );
}
