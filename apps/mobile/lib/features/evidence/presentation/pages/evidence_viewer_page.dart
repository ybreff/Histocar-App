import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../providers/evidence_controller.dart';
import '../providers/evidence_lock_provider.dart';
import '../../../orders/presentation/providers/order_detail_controller.dart';
import '../../domain/logic/evidence_rules.dart';
import '../../domain/entities/evidence_entities.dart';

const maxCaptionLength = 500;

/// Visor a pantalla completa: desliza entre fotos, amplía con pellizco, edita la descripción,
/// cambia la visibilidad y borra (según permisos y la regla de 24 h).
class EvidenceViewerPage extends ConsumerStatefulWidget {
  const EvidenceViewerPage({
    required this.orderId,
    required this.initialId,
    super.key,
  });

  final String orderId;
  final String initialId;

  @override
  ConsumerState<EvidenceViewerPage> createState() => _EvidenceViewerPageState();
}

class _EvidenceViewerPageState extends ConsumerState<EvidenceViewerPage> {
  PageController? _controller;
  int _index = 0;

  List<EvidenceItem> _images(List<EvidenceItem> all) => [
    for (final i in all)
      if (!i.isPdf) i,
  ];

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _editCaption(EvidenceItem item) async {
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => _CaptionDialog(initial: item.caption ?? ''),
    );
    if (saved == null) return;
    try {
      await ref
          .read(evidenceListProvider(widget.orderId).notifier)
          .setCaption(item.id, saved);
    } catch (e) {
      _toast(apiErrorMessage(e));
    }
  }

  Future<void> _toggleShared(EvidenceItem item) async {
    final next = item.visibility == EvidenceVisibility.shared
        ? EvidenceVisibility.internal
        : EvidenceVisibility.shared;
    try {
      await ref
          .read(evidenceListProvider(widget.orderId).notifier)
          .setVisibility(item.id, next);
    } catch (e) {
      _toast(apiErrorMessage(e));
    }
  }

  Future<void> _delete(EvidenceItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar foto'),
        content: const Text(
          '¿Querés eliminar esta foto? No se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(evidenceListProvider(widget.orderId).notifier)
          .delete(item.id);
      if (mounted &&
          _images(
            ref.read(evidenceListProvider(widget.orderId)).value ?? const [],
          ).isEmpty) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      _toast(apiErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final images = _images(
      ref.watch(evidenceListProvider(widget.orderId)).value ?? const [],
    );
    if (images.isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('No hay fotos.')),
      );
    }
    _controller ??= PageController(
      initialPage: images
          .indexWhere((i) => i.id == widget.initialId)
          .clamp(0, images.length - 1),
    );
    _index =
        (_controller!.hasClients
                ? (_controller!.page?.round() ?? _index)
                : _controller!.initialPage)
            .clamp(0, images.length - 1);
    final item = images[_index];
    final me = ref.watch(meProvider);
    final canDelete =
        me != null &&
        canDeleteEvidence(
          permissions: me.permissions,
          userId: me.user.id,
          item: item,
          now: DateTime.now(),
          orderStatus: ref
              .watch(orderDetailProvider(widget.orderId))
              .value
              ?.status,
          receptionSigned: ref.watch(receptionSignedProvider(widget.orderId)),
        );
    final canUpdate = me?.can('evidence.update') ?? false;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('${_index + 1} de ${images.length}'),
        actions: [
          if (canUpdate)
            IconButton(
              tooltip: item.visibility == EvidenceVisibility.shared
                  ? 'Dejar interna'
                  : 'Compartir con el cliente',
              icon: Icon(
                item.visibility == EvidenceVisibility.shared
                    ? Icons.visibility
                    : Icons.visibility_off,
              ),
              onPressed: item.isHeic ? null : () => _toggleShared(item),
            ),
          if (canDelete)
            IconButton(
              tooltip: 'Eliminar',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(item),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _controller,
              itemCount: images.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(
                  child: Image.network(
                    images[i].previewUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stack) => const Icon(
                      Icons.image_not_supported_outlined,
                      color: Colors.white54,
                      size: 48,
                    ),
                    loadingBuilder: (context, child, progress) =>
                        progress == null
                        ? child
                        : const Center(child: CircularProgressIndicator()),
                  ),
                ),
              ),
            ),
          ),
          Material(
            color: Colors.black,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: canUpdate ? () => _editCaption(item) : null,
                      child: Text(
                        (item.caption == null || item.caption!.isEmpty)
                            ? (canUpdate
                                  ? 'Agregar descripción'
                                  : 'Sin descripción')
                            : item.caption!,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${item.stage.label} · ${item.visibility.label}\n'
                      '${item.uploadedByName ?? 'Subida por otra persona'} · ${formatDateTime(item.createdAt)}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Diálogo de descripción. Es un widget con estado para que el controlador se libere cuando el
/// diálogo termina de cerrarse (liberarlo antes rompe la animación de salida).
class _CaptionDialog extends StatefulWidget {
  const _CaptionDialog({required this.initial});

  final String initial;

  @override
  State<_CaptionDialog> createState() => _CaptionDialogState();
}

class _CaptionDialogState extends State<_CaptionDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Descripción'),
    content: TextField(
      controller: _text,
      maxLength: maxCaptionLength,
      minLines: 2,
      maxLines: 5,
      autofocus: true,
      decoration: const InputDecoration(hintText: 'Qué se ve en la foto'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
        onPressed: () => Navigator.pop(context, _text.text),
        child: const Text('Guardar'),
      ),
    ],
  );
}
