import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../providers/order_detail_controller.dart';
import '../../domain/logic/summary_edit.dart';
import '../../domain/entities/order_entities.dart';
import '../../../portal_link/presentation/widgets/portal_link_block.dart';
import '../../../../core/ui/notice_banner.dart';
import '../../../auth/domain/entities/permissions.dart';
import '../../domain/entities/order_requests.dart';
import '../../../../core/error/api_exception.dart';

/// Resumen de la orden: motivo, diagnóstico (interno), nota al cliente y fecha prometida.
/// Editable con `work_orders.update` mientras la orden esté abierta. Guarda solo lo cambiado
/// (`PATCH` con `If-Match`). Si la orden cambió (412), "Recargar" trae la versión nueva y
/// conserva lo que el usuario escribió.
class SummaryTab extends ConsumerStatefulWidget {
  const SummaryTab({required this.order, super.key});

  final WorkOrderDetail order;

  @override
  ConsumerState<SummaryTab> createState() => _SummaryTabState();
}

class _SummaryTabState extends ConsumerState<SummaryTab>
    with AutomaticKeepAliveClientMixin {
  late final TextEditingController _complaint;
  late final TextEditingController _diagnosis;
  late final TextEditingController _publicNote;
  late SummaryEdits _baseline;
  String? _promisedAt;

  bool _saving = false;
  String? _banner;
  bool _bannerStale = false;
  Map<String, String> _serverFieldErrors = {};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _baseline = SummaryEdits.fromOrder(widget.order);
    _complaint = TextEditingController(text: _baseline.complaint)
      ..addListener(_onChanged);
    _diagnosis = TextEditingController(text: _baseline.diagnosis)
      ..addListener(_onChanged);
    _publicNote = TextEditingController(text: _baseline.publicNote)
      ..addListener(_onChanged);
    _promisedAt = _baseline.promisedAt;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDirty());
  }

  @override
  void didUpdateWidget(SummaryTab old) {
    super.didUpdateWidget(old);
    if (identical(old.order, widget.order)) return;
    // keepDirtyValues: un campo sin tocar toma el valor nuevo del servidor; uno editado se conserva.
    final next = SummaryEdits.fromOrder(widget.order);
    if (_complaint.text == _baseline.complaint) {
      _complaint.text = next.complaint;
    }
    if (_diagnosis.text == _baseline.diagnosis) {
      _diagnosis.text = next.diagnosis;
    }
    if (_publicNote.text == _baseline.publicNote) {
      _publicNote.text = next.publicNote;
    }
    if (_promisedAt == _baseline.promisedAt) _promisedAt = next.promisedAt;
    _baseline = next;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDirty());
  }

  @override
  void dispose() {
    _complaint.dispose();
    _diagnosis.dispose();
    _publicNote.dispose();
    super.dispose();
  }

  SummaryEdits get _edits => SummaryEdits(
    complaint: _complaint.text,
    diagnosis: _diagnosis.text,
    publicNote: _publicNote.text,
    promisedAt: _promisedAt,
  );

  OrderPatch get _patch => buildSummaryPatch(widget.order, _edits);

  void _onChanged() {
    if (_serverFieldErrors.isNotEmpty) _serverFieldErrors = {};
    setState(() {});
    _syncDirty();
  }

  void _syncDirty() {
    if (!mounted) return;
    ref
        .read(draftDirtyProvider(widget.order.id).notifier)
        .set('summary', dirty: !_patch.isEmpty);
  }

  void _discard() {
    _complaint.text = _baseline.complaint;
    _diagnosis.text = _baseline.diagnosis;
    _publicNote.text = _baseline.publicNote;
    setState(() {
      _promisedAt = _baseline.promisedAt;
      _banner = null;
      _serverFieldErrors = {};
    });
    _syncDirty();
  }

  Future<void> _save() async {
    final patch = _patch;
    if (_saving || patch.isEmpty || validateSummary(_edits).isNotEmpty) return;
    setState(() {
      _saving = true;
      _banner = null;
    });
    try {
      await ref
          .read(orderDetailProvider(widget.order.id).notifier)
          .saveSummary(patch);
      if (!mounted) return;
      setState(() => _saving = false);
      _syncDirty();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Cambios guardados.')));
    } catch (e) {
      if (!mounted) return;
      final api = asApiException(e);
      final stale =
          api.isPreconditionFailed ||
          (api.isConflict && api.code == 'WORK_ORDER_CLOSED');
      final fieldErrors = <String, String>{
        for (final f in api.fieldErrors) f.path.split('.').first: f.message,
      };
      setState(() {
        _saving = false;
        _bannerStale = stale;
        _serverFieldErrors = fieldErrors;
        _banner = fieldErrors.isNotEmpty
            ? apiErrorMessage(api)
            : apiErrorMessage(e);
      });
    }
  }

  Future<void> _reload() async {
    await ref.read(orderDetailProvider(widget.order.id).notifier).reload();
    if (mounted) setState(() => _banner = null);
  }

  Future<void> _pickPromisedAt() async {
    final initial = _promisedAt == null
        ? toWorkshopTime(DateTime.now().toUtc())
        : workshopWallTime(_promisedAt!);
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
      helpText: 'Entrega prometida',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
    );
    if (time == null) return;
    _setPromised(
      workshopWallTimeToUtcIso(
        DateTime(date.year, date.month, date.day, time.hour, time.minute),
      ),
    );
  }

  void _setPromised(String? iso) {
    setState(() => _promisedAt = iso);
    _syncDirty();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final order = widget.order;
    final canEdit =
        ref.watch(canProvider(Perm.workOrdersUpdate)) &&
        !order.status.isTerminal;
    final errors = {...validateSummary(_edits), ..._serverFieldErrors};
    final dirty = !_patch.isEmpty;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (_banner != null)
          NoticeBanner(
            _banner!,
            tone: _bannerStale ? NoticeTone.warning : NoticeTone.error,
            actionLabel: _bannerStale ? 'Recargar' : null,
            onAction: _bannerStale ? _reload : null,
          ),
        _field(
          label: 'Motivo de ingreso',
          controller: _complaint,
          max: maxComplaintLength,
          error: errors['customerComplaint'],
          canEdit: canEdit,
        ),
        _field(
          label: 'Diagnóstico (interno)',
          helper: 'Solo lo ve el taller.',
          controller: _diagnosis,
          max: maxDiagnosisLength,
          error: errors['diagnosis'],
          canEdit: canEdit,
        ),
        _field(
          label: 'Nota para el cliente',
          helper: 'La ve el propietario en el enlace de seguimiento.',
          controller: _publicNote,
          max: maxPublicNoteLength,
          error: errors['publicNote'],
          canEdit: canEdit,
        ),
        _promisedAtRow(canEdit),
        PortalLinkBlock(orderId: order.id),
        if (canEdit) ...[
          const SizedBox(height: 16),
          FilledButton(
            onPressed: (dirty && errors.isEmpty && !_saving) ? _save : null,
            child: _saving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(dirty ? 'Guardar cambios' : 'Sin cambios'),
          ),
          if (dirty)
            TextButton(
              onPressed: _saving ? null : _discard,
              child: const Text('Descartar cambios'),
            ),
        ],
      ],
    );
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required int max,
    required bool canEdit,
    String? helper,
    String? error,
  }) {
    if (!canEdit) {
      final theme = Theme.of(context);
      final empty = controller.text.trim().isEmpty;
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              empty ? 'Sin datos' : controller.text,
              style: empty
                  ? theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.outline,
                    )
                  : theme.textTheme.bodyMedium,
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextField(
        controller: controller,
        minLines: 2,
        maxLines: 8,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [LengthLimitingTextInputFormatter(max + 200)],
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          errorText: error,
          alignLabelWithHint: true,
        ),
      ),
    );
  }

  Widget _promisedAtRow(bool canEdit) {
    final theme = Theme.of(context);
    final text = _promisedAt == null
        ? 'Sin fecha'
        : formatDateTime(_promisedAt!);
    if (!canEdit) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Entrega prometida', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(text),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Entrega prometida', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(text, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton(
              onPressed: _pickPromisedAt,
              child: const Text('Elegir fecha y hora'),
            ),
            OutlinedButton(
              onPressed: () =>
                  _setPromised(promisedAtAtSix(DateTime.now().toUtc())),
              child: const Text('Hoy 18:00'),
            ),
            OutlinedButton(
              onPressed: () => _setPromised(
                promisedAtAtSix(DateTime.now().toUtc(), addDays: 1),
              ),
              child: const Text('Mañana 18:00'),
            ),
            if (_promisedAt != null)
              TextButton(
                onPressed: () => _setPromised(null),
                child: const Text('Quitar fecha'),
              ),
          ],
        ),
      ],
    );
  }
}
