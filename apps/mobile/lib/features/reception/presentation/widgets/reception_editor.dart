import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../evidence/presentation/providers/evidence_controller.dart';
import '../../../evidence/domain/entities/evidence_entities.dart';
import '../../../orders/presentation/providers/order_detail_controller.dart';
import '../../../orders/domain/entities/order_entities.dart';
import '../../../../core/ui/notice_banner.dart';
import '../providers/reception_controller.dart';
import '../../domain/repositories/reception_draft_store.dart';
import '../../domain/entities/reception_draft.dart';
import '../../domain/entities/reception_model.dart';
import '../pages/signature_page.dart';
import 'checklist_section.dart';
import 'damages_section.dart';
import 'fuel_gauge.dart';
import '../../../../core/error/api_exception.dart';

/// Editor de la recepción. El usuario va completando un borrador que se guarda solo en el
/// dispositivo (no en el servidor); "Guardar" lo envía con `PUT` + `If-Match`. Si otra persona
/// guardó mientras tanto, "Recargar" trae lo nuevo y conserva lo que el usuario tocó.
class ReceptionEditor extends ConsumerStatefulWidget {
  const ReceptionEditor({
    required this.order,
    required this.reception,
    this.onShowPhotos,
    super.key,
  });

  final WorkOrderDetail order;
  final Reception reception;

  /// Lleva a la pestaña de fotos (etapa Recepción ya elegida).
  final VoidCallback? onShowPhotos;

  @override
  ConsumerState<ReceptionEditor> createState() => _ReceptionEditorState();
}

class _ReceptionEditorState extends ConsumerState<ReceptionEditor> {
  late ReceptionDraft _draft;
  late ReceptionDraft _baseline;
  late final TextEditingController _mileage;
  late final TextEditingController _belongings;
  Timer? _autosave;
  bool _restored = false;
  bool _saving = false;
  String? _banner;
  bool _bannerStale = false;
  Map<String, String> _serverErrors = {};

  String get _orderId => widget.order.id;
  String get _identity => ref.read(sessionIdentityProvider) ?? '';
  ReceptionDraftStore get _store => ref.read(receptionDraftStoreProvider);

  bool get _dirty => !_draft.sameContentAs(_baseline);

  @override
  void initState() {
    super.initState();
    _baseline = ReceptionDraft.fromReception(widget.reception);
    _draft = _baseline;
    _mileage = TextEditingController(text: _draft.mileage);
    _belongings = TextEditingController(text: _draft.belongings);
    _restore();
  }

  Future<void> _restore() async {
    final stored = await _store.load(_identity, _orderId);
    if (!mounted) return;
    if (stored != null) {
      final server = ReceptionDraft.fromReception(widget.reception);
      final same =
          stored.baseVersion == widget.reception.version &&
          stored.baseline.sameContentAs(server);
      setState(() {
        _draft = same
            ? stored.draft
            : mergeDraft(
                oldBaseline: stored.baseline,
                draft: stored.draft,
                newServer: server,
              );
        _baseline = server;
        _syncControllers();
      });
    }
    _restored = true;
    _afterChange();
  }

  @override
  void didUpdateWidget(ReceptionEditor old) {
    super.didUpdateWidget(old);
    if (identical(old.reception, widget.reception)) return;
    final server = ReceptionDraft.fromReception(widget.reception);
    setState(() {
      _draft = mergeDraft(
        oldBaseline: _baseline,
        draft: _draft,
        newServer: server,
      );
      _baseline = server;
      _syncControllers();
    });
    _afterChange();
  }

  @override
  void dispose() {
    _autosave?.cancel();
    _mileage.dispose();
    _belongings.dispose();
    super.dispose();
  }

  void _syncControllers() {
    if (_mileage.text != _draft.mileage) _mileage.text = _draft.mileage;
    if (_belongings.text != _draft.belongings) {
      _belongings.text = _draft.belongings;
    }
  }

  /// Aplica un cambio sobre el borrador vigente al momento del evento.
  void _update(ReceptionDraft Function(ReceptionDraft) change) =>
      _set(change(_draft));

  void _set(ReceptionDraft next) {
    setState(() {
      _draft = next;
      if (_serverErrors.isNotEmpty) _serverErrors = {};
    });
    _afterChange();
  }

  /// Marca la sección como sucia (para avisar al salir) y programa el autoguardado local.
  /// Riverpod no permite modificar un provider durante la construcción (`didUpdateWidget`), así que
  /// la marca se aplica al terminar el frame.
  void _afterChange() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(draftDirtyProvider(_orderId).notifier)
            .set('reception', dirty: _dirty);
      }
    });
    if (!_restored) return;
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 600), _persist);
  }

  Future<void> _persist() async {
    if (!mounted) return;
    if (_dirty) {
      await _store.save(
        _identity,
        _orderId,
        StoredReceptionDraft(
          draft: _draft,
          baseline: _baseline,
          baseVersion: widget.reception.version,
        ),
      );
    } else {
      await _store.delete(_identity, _orderId);
    }
  }

  void _discard() {
    setState(() {
      _draft = _baseline;
      _banner = null;
      _serverErrors = {};
      _syncControllers();
    });
    _afterChange();
  }

  Future<void> _save() async {
    if (_saving || _draft.validate().isNotEmpty) return;
    setState(() {
      _saving = true;
      _banner = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await ref
          .read(receptionProvider(_orderId).notifier)
          .save(_draft);
      _autosave?.cancel();
      await _store.delete(_identity, _orderId);
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.mileageDecreased
                ? 'Recepción guardada. El kilometraje es menor que la última lectura del vehículo: revisá que sea correcto.'
                : 'Recepción guardada',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final api = asApiException(e);
      final stale = api.isPreconditionFailed;
      final reload =
          stale ||
          api.code == 'RECEPTION_ALREADY_SIGNED' ||
          api.code == 'WORK_ORDER_CLOSED';
      setState(() {
        _saving = false;
        _bannerStale = reload;
        _serverErrors = {
          for (final f in api.fieldErrors) f.path.split('.').first: f.message,
        };
        _banner = stale
            ? 'La recepción cambió mientras la editabas (otra persona la guardó). '
                  'Recargá para ver la versión actual: tus cambios se conservan.'
            : apiErrorMessage(api);
      });
    }
  }

  Future<void> _reload() async {
    await ref.read(receptionProvider(_orderId).notifier).reload();
    if (mounted) setState(() => _banner = null);
  }

  Future<void> _sign() async {
    final result = await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        fullscreenDialog: true,
        builder: (_) => SignaturePage(
          orderId: _orderId,
          version: widget.reception.version,
          customerName: widget.order.customer.fullName,
        ),
      ),
    );
    if (!mounted) return;
    if (result is Reception) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Recepción firmada')));
    } else if (result is String) {
      setState(() {
        _banner = result;
        _bannerStale = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final errors = {..._draft.validate(), ..._serverErrors};
    final dirty = _dirty;
    final exists = widget.reception.exists;
    final canSave = (dirty || !exists) && errors.isEmpty && !_saving;
    final canSign = exists && !dirty && !_saving;
    final photos = ref.watch(evidenceListProvider(_orderId)).value;
    final receptionPhotos = photos
        ?.where((i) => i.stage == EvidenceStage.reception)
        .length;

    return Column(
      children: [
        Expanded(
          child: ListView(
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
              _title('Fotos de ingreso'),
              Text(
                'Las fotos de ingreso quedan en la pestaña Fotos, etapa Recepción, solo para el taller.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: () {
                  ref
                      .read(captureDraftProvider(_orderId).notifier)
                      .setStage(EvidenceStage.reception);
                  widget.onShowPhotos?.call();
                },
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(
                  receptionPhotos == null || receptionPhotos == 0
                      ? 'Fotos de ingreso'
                      : 'Fotos de ingreso ($receptionPhotos)',
                ),
              ),
              _title('Kilometraje y combustible'),
              TextField(
                controller: _mileage,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (v) => _set(_draft.copyWith(mileage: v)),
                decoration: InputDecoration(
                  labelText: 'Kilometraje (km)',
                  errorText: errors['mileage'],
                ),
              ),
              const SizedBox(height: 16),
              Text('Nivel de combustible', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              FuelGauge(
                level: _draft.fuel,
                onChanged: (v) => _set(_draft.copyWith(fuel: () => v)),
              ),
              _title('Checklist de ingreso'),
              ChecklistSection(
                draft: _draft,
                onUpdate: _update,
                errors: errors,
              ),
              _title('Daños visibles'),
              DamagesSection(draft: _draft, onUpdate: _update, errors: errors),
              _title('Objetos dentro del vehículo'),
              TextField(
                controller: _belongings,
                minLines: 2,
                maxLines: 5,
                onChanged: (v) => _set(_draft.copyWith(belongings: v)),
                decoration: InputDecoration(
                  labelText: 'Objetos dentro del vehículo',
                  hintText: 'Ej.: cargador de celular, silla de bebé, herramientas en el baúl.',
                  errorText: errors['belongings'],
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
        Material(
          elevation: 8,
          color: theme.colorScheme.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          dirty
                              ? 'Hay cambios sin guardar'
                              : (exists
                                    ? 'Todo guardado'
                                    : 'Todavía no guardaste'),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      if (dirty)
                        TextButton(
                          onPressed: _saving ? null : _discard,
                          child: const Text('Descartar cambios'),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: canSave ? _save : null,
                          child: _saving
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Guardar'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Tooltip(
                          message: !exists
                              ? 'Guardá la recepción para poder pedir la firma.'
                              : (dirty
                                    ? 'Guardá los cambios para poder pedir la firma.'
                                    : ''),
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(44),
                            ),
                            onPressed: canSign ? _sign : null,
                            child: const Text('Firma del cliente'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(t, style: Theme.of(context).textTheme.titleMedium),
  );
}
