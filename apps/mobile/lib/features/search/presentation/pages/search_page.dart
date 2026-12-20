import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../../core/ui/state_views.dart';
import '../../../../core/ui/status_badge.dart';
import '../../domain/entities/search_entities.dart';

/// Búsqueda global: patente, nombre (tolera errores de tipeo), teléfono, documento o número de
/// orden. Resultados agrupados (clientes, vehículos, órdenes), con espera de 250 ms al escribir.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _query = TextEditingController();
  Timer? _debounce;
  int _generation = 0;
  SearchResults? _results;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      _generation++;
      setState(() {
        _results = null;
        _loading = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), () => _search(q));
  }

  Future<void> _search(String q) async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await ref.read(searchRepositoryProvider).search(q);
      if (!mounted || generation != _generation) return;
      setState(() {
        _results = r;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = apiErrorMessage(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Buscar')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _query,
              autofocus: false,
              textInputAction: TextInputAction.search,
              maxLength: 100,
              onChanged: _onChanged,
              decoration: InputDecoration(
                labelText: 'Buscar',
                hintText: 'Patente, nombre, teléfono, documento u orden',
                prefixIcon: const Icon(Icons.search),
                counterText: '',
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Borrar búsqueda',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _query.clear();
                          _onChanged('');
                        },
                      ),
              ),
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading && _results == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ErrorView(
        title: 'No pudimos buscar',
        message: _error!,
        onRetry: () => _search(_query.text.trim()),
      );
    }
    final r = _results;
    if (r == null) {
      return const EmptyView(
        title: 'Buscá una orden, un vehículo o un cliente',
        description:
            'Escribí la patente, el nombre, el teléfono o el número de orden.',
      );
    }
    if (r.isEmpty) {
      return const EmptyView(
        title: 'Sin resultados',
        description:
            'Probá con otra patente, otro nombre o el número de orden.',
      );
    }
    return ListView(
      children: [
        if (r.orders.isNotEmpty) ...[
          _header('Órdenes'),
          for (final o in r.orders)
            ListTile(
              key: ValueKey('order-${o.id}'),
              title: Text(formatWorkOrderNumber(o.number)),
              subtitle: Text('${o.plate} · ${o.customerName}'),
              trailing: StatusBadge(o.status),
              onTap: () => context.push('/orders/${o.id}'),
            ),
        ],
        if (r.vehicles.isNotEmpty) ...[
          _header('Vehículos'),
          for (final v in r.vehicles)
            ListTile(
              key: ValueKey('vehicle-${v.id}'),
              leading: const Icon(Icons.directions_car_outlined),
              title: Text(
                v.description.isEmpty
                    ? v.plate
                    : '${v.plate} · ${v.description}',
              ),
              subtitle: Text(v.customerName),
              onTap: () => context.push('/vehicles/${v.id}'),
            ),
        ],
        if (r.customers.isNotEmpty) ...[
          _header('Clientes'),
          for (final c in r.customers)
            ListTile(
              key: ValueKey('customer-${c.id}'),
              leading: const Icon(Icons.person_outline),
              title: Text(c.fullName),
              subtitle: c.phone == null ? null : Text(c.phone!),
              onTap: () => context.push('/customers/${c.id}'),
            ),
        ],
      ],
    );
  }

  Widget _header(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(t, style: Theme.of(context).textTheme.titleSmall),
  );
}
