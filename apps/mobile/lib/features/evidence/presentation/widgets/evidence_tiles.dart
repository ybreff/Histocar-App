import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../domain/entities/upload_job.dart';
import '../../domain/entities/evidence_entities.dart';

/// Miniatura de una evidencia ya en el servidor.
class EvidenceTile extends StatelessWidget {
  const EvidenceTile({
    required this.item,
    required this.selected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
    super.key,
  });

  final EvidenceItem item;
  final bool selected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: item.isPdf
          ? 'Documento PDF ${item.fileName ?? ''}'
          : 'Foto de ${item.stage.label}',
      selected: selected,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (item.isPdf)
              ColoredBox(
                color: theme.colorScheme.surfaceContainerHighest,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.picture_as_pdf, size: 36),
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        item.fileName ?? 'PDF',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                  ],
                ),
              )
            else
              Image.network(
                item.previewUrl,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) => ColoredBox(
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: const Center(
                    child: Icon(Icons.image_not_supported_outlined),
                  ),
                ),
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : ColoredBox(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
              ),
            Positioned(
              left: 4,
              top: 4,
              child: Wrap(
                spacing: 4,
                children: [
                  if (item.isProcessing) const _Chip('Procesando'),
                  if (item.isHeic && !item.isThumbnail)
                    const _Chip('Sin miniatura'),
                  if (item.visibility == EvidenceVisibility.shared)
                    const _Chip('Cliente', icon: Icons.visibility),
                ],
              ),
            ),
            if (selectionMode)
              Positioned(
                right: 4,
                top: 4,
                child: Icon(
                  selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: selected ? theme.colorScheme.primary : Colors.white,
                  semanticLabel: selected ? 'Seleccionada' : 'No seleccionada',
                ),
              ),
            if (selected)
              IgnorePointer(
                child: ColoredBox(
                  color: theme.colorScheme.primary.withValues(alpha: 0.25),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, {this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: Colors.white),
          const SizedBox(width: 3),
        ],
        Text(text, style: const TextStyle(color: Colors.white, fontSize: 10)),
      ],
    ),
  );
}

String uploadStatusLabel(UploadJob job, double? progress) =>
    switch (job.status) {
      UploadJobStatus.queued => 'En cola',
      UploadJobStatus.preparing => 'Preparando',
      UploadJobStatus.uploading =>
        progress == null || progress == 0
            ? 'Subiendo'
            : 'Subiendo ${(progress * 100).round()} %',
      UploadJobStatus.confirming => 'Confirmando',
      UploadJobStatus.failed => 'No se subió',
    };

/// Foto en camino (todavía local). Si falló, al tocarla ofrece Reintentar o Descartar.
class PendingTile extends ConsumerWidget {
  const PendingTile({required this.job, super.key});

  final UploadJob job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final engine = ref.read(uploadEngineProvider);
    final isPdf = job.mimeType == pdfMime;
    return InkWell(
      onTap: job.isFailed ? () => _showFailed(context, ref) : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (isPdf)
            ColoredBox(
              color: theme.colorScheme.surfaceContainerHighest,
              child: const Center(child: Icon(Icons.picture_as_pdf, size: 36)),
            )
          else
            Image.file(
              File(job.path),
              fit: BoxFit.cover,
              cacheWidth: 400,
              errorBuilder: (context, error, stack) => ColoredBox(
                color: theme.colorScheme.surfaceContainerHighest,
                child: const Center(child: Icon(Icons.image_outlined)),
              ),
            ),
          ColoredBox(
            color: Colors.black.withValues(alpha: job.isFailed ? 0.55 : 0.4),
          ),
          Center(
            child: ValueListenableBuilder<Map<String, double>>(
              valueListenable: engine.progress,
              builder: (context, progress, _) {
                final p = progress[job.id];
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (job.isFailed)
                      const Icon(Icons.error_outline, color: Colors.white)
                    else
                      SizedBox(
                        height: 28,
                        width: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          value: (p == null || p == 0) ? null : p,
                          color: Colors.white,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      uploadStatusLabel(job, p),
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                      textAlign: TextAlign.center,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showFailed(BuildContext context, WidgetRef ref) {
    final engine = ref.read(uploadEngineProvider);
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'No se pudo subir la foto',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(job.errorMessage ?? 'Ocurrió un error inesperado.'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  engine.retry(job.id);
                },
                child: const Text('Reintentar'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  engine.discard(job.id);
                },
                child: Text(
                  'Descartar',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
