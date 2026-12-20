import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../../domain/entities/part.dart';
import '../providers/parts_providers.dart';

/// Abre el buscador de repuestos del catálogo; devuelve el elegido o `null` si se cierra.
Future<Part?> pickPart(BuildContext context) => showModalBottomSheet<Part>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => const _PartPickerSheet(),
);

class _PartPickerSheet extends ConsumerStatefulWidget {
  const _PartPickerSheet();

  @override
  ConsumerState<_PartPickerSheet> createState() => _PartPickerSheetState();
}

class _PartPickerSheetState extends ConsumerState<_PartPickerSheet> {
  final _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = text.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(partSearchProvider(_query));
    final height = MediaQuery.sizeOf(context).height * 0.7;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  labelText: 'Repuesto del catálogo',
                  hintText: 'Código, nombre o marca',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: _onChanged,
              ),
            ),
            Expanded(
              child: results.when(
                skipLoadingOnReload: true,
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      apiErrorMessage(e),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                data: (parts) => parts.isEmpty
                    ? const Center(child: Text('No encontramos repuestos.'))
                    : ListView.separated(
                        itemCount: parts.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) => _PartTile(
                          part: parts[i],
                          onTap: () => Navigator.pop(context, parts[i]),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PartTile extends StatelessWidget {
  const _PartTile({required this.part, required this.onTap});

  final Part part;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      title: Text(part.name),
      subtitle: Text(part.code),
      trailing: Text(
        'En stock: ${formatQuantity(part.onHand)} ${part.unit}',
        style: TextStyle(color: part.onHand <= 0 ? scheme.error : null),
      ),
      onTap: onTap,
    );
  }
}
