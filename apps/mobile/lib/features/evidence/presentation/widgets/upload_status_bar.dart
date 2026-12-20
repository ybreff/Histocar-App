import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../domain/entities/upload_job.dart';

/// Indicador de subidas: "Subiendo N fotos…" con progreso, o aviso de las que fallaron.
/// Con [orderId] cuenta solo las de esa orden; sin él, todas (indicador global).
class UploadStatusBar extends ConsumerWidget {
  const UploadStatusBar({this.orderId, this.onTapFailed, super.key});

  final String? orderId;
  final VoidCallback? onTapFailed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs =
        ref.watch(uploadJobsProvider(orderId)).value ?? const <UploadJob>[];
    if (jobs.isEmpty) return const SizedBox.shrink();
    final active = jobs.where((j) => j.isActive).toList();
    final failed = jobs.where((j) => j.isFailed).length;
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (active.isNotEmpty)
          Material(
            color: theme.colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    active.length == 1
                        ? 'Subiendo 1 foto…'
                        : 'Subiendo ${active.length} fotos…',
                    style: TextStyle(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ValueListenableBuilder<Map<String, double>>(
                    valueListenable: ref.read(uploadEngineProvider).progress,
                    builder: (context, progress, _) {
                      final values = [
                        for (final j in active) progress[j.id] ?? 0.0,
                      ];
                      final avg = values.isEmpty
                          ? null
                          : values.reduce((a, b) => a + b) / values.length;
                      return LinearProgressIndicator(
                        value: (avg == null || avg == 0) ? null : avg,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        if (failed > 0)
          Material(
            color: theme.colorScheme.errorContainer,
            child: InkWell(
              onTap: onTapFailed,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 18,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        failed == 1
                            ? '1 foto no se pudo subir. Tocá para revisarla.'
                            : '$failed fotos no se pudieron subir. Tocá para revisarlas.',
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
