import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../../../../core/ui/notice_banner.dart';
import '../providers/portal_link_controller.dart';
import '../../../../core/utils/idempotency_keys.dart';
import '../../../auth/domain/entities/permissions.dart';
import '../../domain/entities/portal_link_entities.dart';

/// "Enlace del cliente": el cliente sigue el estado de su vehículo (y las fotos que se compartan)
/// sin crear cuenta. Con `portal_link.manage`. El enlace completo se muestra UNA vez: el servidor
/// solo guarda su huella.
class PortalLinkBlock extends ConsumerStatefulWidget {
  const PortalLinkBlock({required this.orderId, super.key});

  final String orderId;

  @override
  ConsumerState<PortalLinkBlock> createState() => _PortalLinkBlockState();
}

class _PortalLinkBlockState extends ConsumerState<PortalLinkBlock> {
  final _keys = IdempotencyKeys();
  PortalLinkCreated? _created;
  bool _busy = false;
  String? _error;

  Future<void> _generate({bool confirm = false}) async {
    if (_busy) return;
    if (confirm) {
      final ok = await _confirm(
        title: 'Generar un enlace nuevo',
        text: 'El enlace anterior deja de funcionar enseguida: si ya se lo mandaste al cliente, vas a tener que enviarle el nuevo.',
        action: 'Sí, generar uno nuevo',
      );
      if (ok != true) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Misma clave en los reintentos del mismo intento: el servidor devuelve el mismo enlace.
      final created = await ref
          .read(portalLinkRepositoryProvider)
          .create(widget.orderId, idempotencyKey: _keys.keyFor(widget.orderId));
      _keys.renew();
      await ref
          .read(portalLinkStatusProvider(widget.orderId).notifier)
          .reload();
      if (mounted) setState(() => _created = created);
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke() async {
    if (_busy) return;
    final ok = await _confirm(
      title: 'Revocar el enlace',
      text: 'El cliente deja de ver el seguimiento de esta orden. Podés generar otro enlace cuando quieras.',
      action: 'Sí, revocar',
    );
    if (ok != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(portalLinkRepositoryProvider).revoke(widget.orderId);
      await ref
          .read(portalLinkStatusProvider(widget.orderId).notifier)
          .reload();
      if (mounted) {
        setState(() => _created = null);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Enlace revocado')));
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _confirm({
    required String title,
    required String text,
    required String action,
  }) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );

  Future<void> _copy(String url) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: url));
      messenger.showSnackBar(const SnackBar(content: Text('Enlace copiado')));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'No pudimos copiar: seleccioná el enlace y copialo a mano.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(canProvider(Perm.portalLinkManage))) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final status = ref.watch(portalLinkStatusProvider(widget.orderId));
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Enlace del cliente', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                'El cliente ve el estado de su auto y las fotos que compartas, sin crear cuenta ni instalar nada.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              if (_error != null) NoticeBanner(_error!, tone: NoticeTone.error),
              status.when(
                skipLoadingOnReload: true,
                loading: () => const Padding(
                  padding: EdgeInsets.all(8),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (e, _) => NoticeBanner(
                  'No pudimos consultar el enlace.',
                  tone: NoticeTone.error,
                  actionLabel: 'Reintentar',
                  onAction: () =>
                      ref.invalidate(portalLinkStatusProvider(widget.orderId)),
                ),
                data: _statusBody,
              ),
              if (_created != null) _createdCard(_created!),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusBody(PortalLinkStatus s) {
    final now = DateTime.now();
    final String label;
    if (s.active) {
      label = 'Activo hasta el ${formatDate(s.expiresAt!)}';
    } else if (s.isExpired(now)) {
      label = 'Vencido el ${formatDate(s.expiresAt!)}';
    } else if (s.expiresAt != null) {
      label = 'Revocado';
    } else {
      label = 'Todavía no generaste un enlace para esta orden.';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Estado del enlace',
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        if (s.active) ...[
          const SizedBox(height: 4),
          Text(
            s.lastAccessAt == null
                ? 'El cliente todavía no lo abrió.'
                : 'Último acceso: ${formatDateTime(s.lastAccessAt!)}',
          ),
          Text('Aperturas: ${s.accessCount}'),
        ],
        const SizedBox(height: 12),
        if (s.active)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton(
                onPressed: _busy ? null : () => _generate(confirm: true),
                child: const Text('Generar un enlace nuevo'),
              ),
              TextButton(
                onPressed: _busy ? null : _revoke,
                child: Text(
                  'Revocar enlace',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          )
        else
          FilledButton(
            onPressed: _busy ? null : _generate,
            child: _busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Generar enlace'),
          ),
      ],
    );
  }

  Widget _createdCard(PortalLinkCreated c) {
    final theme = Theme.of(context);
    final launcher = ref.read(fileLauncherProvider);
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Enlace listo para compartir',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          SelectableText(c.url),
          const SizedBox(height: 4),
          Text(
            'Válido hasta el ${formatDate(c.expiresAt)}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => _copy(c.url),
                icon: const Icon(Icons.copy),
                label: const Text('Copiar enlace'),
              ),
              OutlinedButton.icon(
                onPressed: () => launcher.shareText(
                  c.whatsappText.isEmpty ? c.url : c.whatsappText,
                ),
                icon: const Icon(Icons.share),
                label: const Text('Compartir'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final ok = await launcher.openUrl(c.whatsappUrl);
                  if (!ok && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'No pudimos abrir WhatsApp. Copiá el enlace y mandalo a mano.',
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.chat),
                label: const Text('Compartir por WhatsApp'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Este enlace se muestra una sola vez: por seguridad no se puede recuperar después. '
            'Si lo perdés, generá uno nuevo (el anterior deja de funcionar).',
            style: theme.textTheme.bodySmall,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() => _created = null),
              child: const Text('Ya lo copié'),
            ),
          ),
        ],
      ),
    );
  }
}
