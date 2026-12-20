import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/ui/notice_banner.dart';
import '../providers/reception_controller.dart';
import '../../domain/logic/signature_model.dart';
import '../widgets/signature_pad.dart';
import '../../domain/usecases/reception_signer.dart';
import '../../domain/repositories/signature_exporter.dart';

/// Pantalla de firma del cliente. Cierra con la [Reception] firmada, con un `String` (mensaje) si
/// la recepción cambió y hubo que recargarla, o con `null` si se cancela.
class SignaturePage extends ConsumerStatefulWidget {
  const SignaturePage({
    required this.orderId,
    required this.version,
    required this.customerName,
    super.key,
  });

  final String orderId;

  /// Versión de la recepción que el cliente está viendo (`If-Match`).
  final int version;
  final String customerName;

  @override
  ConsumerState<SignaturePage> createState() => _SignaturePageState();
}

class _SignaturePageState extends ConsumerState<SignaturePage> {
  final _pad = SignatureController();
  late final TextEditingController _name = TextEditingController(
    text: widget.customerName,
  );
  bool _confirmed = false;
  bool _submitted = false;
  SignStep? _step;
  String? _error;

  bool get _busy => _step != null;

  @override
  void dispose() {
    _pad.dispose();
    _name.dispose();
    super.dispose();
  }

  String? get _nameError {
    final n = _name.text.trim();
    if (n.length < 2) {
      return 'Indicá el nombre de quien firma (al menos 2 letras).';
    }
    if (n.length > 120) return 'Usá como máximo 120 caracteres.';
    return null;
  }

  String? get _padError => switch (checkSignature(_pad.strokes)) {
    SignatureCheck.ok => null,
    SignatureCheck.blank => 'Dibujá la firma en el recuadro.',
    SignatureCheck.tooShort =>
      'La firma es muy corta. Dibujala completa en el recuadro.',
  };

  Future<void> _submit() async {
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (_nameError != null || _padError != null || !_confirmed || _busy) return;

    final exporter = ref.read(signatureExporterProvider);
    final signer = ref.read(receptionSignerProvider);
    setState(() => _step = SignStep.preparing);
    ExportedSignature? exported;
    try {
      exported = await exporter.export(_pad.strokes);
      final reception = await signer.sign(
        orderId: widget.orderId,
        version: widget.version,
        signedByName: _name.text,
        pngPath: exported.path,
        pngSizeBytes: exported.sizeBytes,
        onStep: (s) {
          if (mounted) {
            setState(() => _step = s);
          }
        },
      );
      ref
          .read(receptionProvider(widget.orderId).notifier)
          .applySigned(reception);
      if (mounted) Navigator.of(context).pop(reception);
    } on SignException catch (e) {
      if (e.needsReload) {
        await ref.read(receptionProvider(widget.orderId).notifier).reload();
        if (mounted) Navigator.of(context).pop(e.message);
        return;
      }
      if (mounted) {
        setState(() {
          _step = null;
          _error = e.message;
        });
      }
    } on SignatureExportException {
      if (mounted) {
        setState(() {
          _step = null;
          _error =
              'No pudimos generar la imagen de la firma. Intentá de nuevo.';
        });
      }
    } finally {
      // La firma es un dato personal: el PNG temporal no debe quedar en el dispositivo.
      if (exported != null) await exporter.cleanup(exported.path);
    }
  }

  String get _stepLabel => switch (_step) {
    SignStep.preparing => 'Preparando la firma…',
    SignStep.uploading => 'Subiendo la firma…',
    SignStep.signing => 'Registrando la firma…',
    null => '',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Firma del cliente'),
          leading: IconButton(
            tooltip: 'Cancelar',
            icon: const Icon(Icons.close),
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Pedile al cliente que revise el acta y firme con el dedo. '
              'Después de firmar, la recepción no se puede modificar.',
            ),
            const SizedBox(height: 16),
            if (_error != null) NoticeBanner(_error!, tone: NoticeTone.error),
            TextField(
              controller: _name,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Nombre de quien firma',
                errorText: _submitted ? _nameError : null,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Declaro haber revisado y estar conforme con el estado del vehículo descrito en esta acta de recepción.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: _pad,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SignaturePad(controller: _pad, enabled: !_busy),
                  if (_submitted && _padError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        _padError!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: (_busy || _pad.isEmpty) ? null : _pad.undo,
                        icon: const Icon(Icons.undo),
                        label: const Text('Deshacer trazo'),
                      ),
                      TextButton.icon(
                        onPressed: (_busy || _pad.isEmpty) ? null : _pad.clear,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Limpiar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _confirmed,
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _confirmed = v ?? false),
              title: const Text(
                'El cliente confirma que revisó el acta y está de acuerdo con su contenido.',
              ),
              subtitle: (_submitted && !_confirmed)
                  ? Text(
                      'Marcá la confirmación para poder firmar.',
                      style: TextStyle(color: theme.colorScheme.error),
                    )
                  : null,
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 12),
                        Text(_stepLabel),
                      ],
                    )
                  : const Text('Firmar y finalizar'),
            ),
          ],
        ),
      ),
    );
  }
}
