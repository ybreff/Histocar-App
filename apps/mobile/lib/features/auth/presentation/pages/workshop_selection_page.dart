import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../domain/entities/auth_entities.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../domain/entities/auth_state.dart';

/// Usuario con varios talleres: elige a cuál entrar.
class WorkshopSelectionPage extends ConsumerStatefulWidget {
  const WorkshopSelectionPage({super.key});

  @override
  ConsumerState<WorkshopSelectionPage> createState() =>
      _WorkshopSelectionPageState();
}

class _WorkshopSelectionPageState extends ConsumerState<WorkshopSelectionPage> {
  String? _busyWorkshopId;
  String? _error;

  Future<void> _select(WorkshopChoice w) async {
    if (_busyWorkshopId != null) return;
    setState(() {
      _busyWorkshopId = w.workshopId;
      _error = null;
    });
    try {
      await ref.read(sessionManagerProvider).selectWorkshop(w.workshopId);
    } catch (e) {
      if (mounted) setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busyWorkshopId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authStateProvider);
    final workshops = state is AuthSelectingWorkshop
        ? state.workshops
        : const <WorkshopChoice>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Elegí tu taller')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          for (final w in workshops)
            Card(
              child: ListTile(
                minVerticalPadding: 12,
                title: Text(w.workshopName),
                subtitle: Text(w.role.label),
                trailing: _busyWorkshopId == w.workshopId
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: () => _select(w),
              ),
            ),
          TextButton(
            onPressed: () => ref.read(sessionManagerProvider).logout(),
            child: const Text('Volver'),
          ),
        ],
      ),
    );
  }
}
