import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../../../../core/ui/state_views.dart';
import '../../../orders/domain/entities/order_entities.dart';
import '../providers/evidence_controller.dart';
import '../providers/evidence_lock_provider.dart';
import '../../domain/entities/upload_job.dart';
import '../../domain/entities/evidence_entities.dart';
import '../../domain/logic/evidence_rules.dart';
import 'capture_actions.dart';
import '../pages/evidence_viewer_page.dart';
import 'evidence_tiles.dart';
import '../../../auth/domain/entities/permissions.dart';

/// Pestaña "Fotos": captura, subidas pendientes y galería por etapa con selección múltiple.
class EvidenceTab extends ConsumerStatefulWidget {
  const EvidenceTab({required this.order, super.key});

  final WorkOrderDetail order;

  @override
  ConsumerState<EvidenceTab> createState() => _EvidenceTabState();
}

class _EvidenceTabState extends ConsumerState<EvidenceTab>
    with AutomaticKeepAliveClientMixin {
  final Set<String> _selected = {};

  @override
  bool get wantKeepAlive => true;

  String get _orderId => widget.order.id;
  bool get _selecting => _selected.isNotEmpty;

  void _toggle(String id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  Future<void> _open(EvidenceItem item, List<EvidenceItem> all) async {
    if (_selecting) return _toggle(item.id);
    if (item.isPdf) {
      await launchUrl(
        Uri.parse(item.previewUrl),
        mode: LaunchMode.externalApplication,
      );
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) =>
            EvidenceViewerPage(orderId: _orderId, initialId: item.id),
      ),
    );
  }

  Future<void> _bulk(EvidenceVisibility v) async {
    final messenger = ScaffoldMessenger.of(context);
    final ids = _selected.toList();
    try {
      final n = await ref
          .read(evidenceListProvider(_orderId).notifier)
          .bulkVisibility(ids, v);
      final skipped = ids.length - n;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            skipped > 0
                ? 'Se actualizaron $n. Los PDF son internos y se omitieron.'
                : (v == EvidenceVisibility.shared
                      ? 'Compartidas con el cliente.'
                      : 'Quedaron internas.'),
          ),
        ),
      );
      setState(_selected.clear);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final canUpload = ref.watch(canProvider(Perm.evidenceUpload));
    final canUpdate = ref.watch(canProvider('evidence.update'));
    final list = ref.watch(evidenceListProvider(_orderId));
    final jobs =
        ref.watch(uploadJobsProvider(_orderId)).value ?? const <UploadJob>[];

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(evidenceListProvider(_orderId).notifier).refresh(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              children: [
                if (canUpload) _CaptureBar(order: widget.order),
                ..._pending(jobs),
                ...list.when(
                  loading: () => const [
                    Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ],
                  error: (e, _) => [
                    SizedBox(
                      height: 260,
                      child: ErrorView(
                        message: apiErrorMessage(e),
                        onRetry: () =>
                            ref.invalidate(evidenceListProvider(_orderId)),
                      ),
                    ),
                  ],
                  data: (items) => _gallery(items, jobs.isEmpty),
                ),
              ],
            ),
          ),
        ),
        if (_selecting && canUpdate) _selectionBar(),
      ],
    );
  }

  List<Widget> _pending(List<UploadJob> jobs) {
    if (jobs.isEmpty) return const [];
    return [
      Text('Subidas en curso', style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      _grid([
        for (final j in jobs) PendingTile(key: ValueKey('job-${j.id}'), job: j),
      ]),
      const SizedBox(height: 16),
    ];
  }

  List<Widget> _gallery(List<EvidenceItem> items, bool noPending) {
    if (items.isEmpty) {
      return [
        if (noPending)
          const SizedBox(
            height: 260,
            child: EmptyView(
              title: 'Todavía no hay fotos',
              description: 'Sacá fotos del vehículo con el botón de la cámara y quedan acá, por etapa.',
            ),
          ),
      ];
    }
    final widgets = <Widget>[];
    for (final stage in EvidenceStage.values) {
      final inStage = items.where((i) => i.stage == stage).toList();
      if (inStage.isEmpty) continue;
      widgets
        ..add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: Text(
              '${stage.label} (${inStage.length})',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        )
        ..add(
          _grid([
            for (final i in inStage)
              EvidenceTile(
                key: ValueKey(i.id),
                item: i,
                selected: _selected.contains(i.id),
                selectionMode: _selecting,
                onTap: () => _open(i, items),
                onLongPress: () => _toggle(i.id),
              ),
          ]),
        );
    }
    return widgets;
  }

  Widget _grid(List<Widget> children) => GridView.count(
    crossAxisCount: 3,
    mainAxisSpacing: 6,
    crossAxisSpacing: 6,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    children: [
      for (final c in children)
        ClipRRect(borderRadius: BorderRadius.circular(8), child: c),
    ],
  );

  Widget _selectionBar() => Material(
    elevation: 8,
    color: Theme.of(context).colorScheme.surface,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(child: Text('${_selected.length} seleccionadas')),
            TextButton(
              onPressed: () => _bulk(EvidenceVisibility.internal),
              child: const Text('Dejar interna'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => _bulk(EvidenceVisibility.shared),
              child: const Text('Compartir'),
            ),
            IconButton(
              tooltip: 'Cancelar selección',
              icon: const Icon(Icons.close),
              onPressed: () => setState(_selected.clear),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Cámara, galería, etapa y visibilidad de la próxima foto.
class _CaptureBar extends ConsumerWidget {
  const _CaptureBar({required this.order});

  final WorkOrderDetail order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(captureDraftProvider(order.id));
    final receptionLocked = ref.watch(receptionSignedProvider(order.id));
    final eff = effectiveCapture(
      draft,
      order.status,
      receptionSigned: receptionLocked,
    );
    final notifier = ref.read(captureDraftProvider(order.id).notifier);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => captureAndEnqueue(
                      ref,
                      context,
                      orderId: order.id,
                      status: order.status,
                      source: CaptureSource.camera,
                    ),
                    icon: const Icon(Icons.photo_camera),
                    label: const Text('Tomar foto'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: () => captureAndEnqueue(
                    ref,
                    context,
                    orderId: order.id,
                    status: order.status,
                    source: CaptureSource.gallery,
                  ),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Galería'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Etapa', style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final s in EvidenceStage.capture)
                  ChoiceChip(
                    label: Text(s.label),
                    selected: eff.stage == s,
                    onSelected:
                        isStageLocked(s, receptionSigned: receptionLocked)
                        ? null
                        : (_) => notifier.setStage(s),
                  ),
              ],
            ),
            if (receptionLocked)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'La recepción ya está firmada: no se pueden agregar fotos de Ingreso.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Visible para el cliente'),
              subtitle: const Text('Aparece en el enlace de seguimiento.'),
              value: eff.visibility == EvidenceVisibility.shared,
              onChanged: (v) => notifier.setVisibility(
                v ? EvidenceVisibility.shared : EvidenceVisibility.internal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
