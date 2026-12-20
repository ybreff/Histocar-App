import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/api_error_messages.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../../../auth/domain/entities/permissions.dart';
import '../../domain/entities/order_document.dart';

enum _Action { view, share }

typedef _Choice = (OrderDocument, _Action);

/// Menú "PDF" de la orden: ver o compartir la orden o el acta de recepción. Con `documents.read`.
/// El archivo se descarga con la sesión (la API exige Bearer) a una carpeta temporal y se abre o
/// comparte con el sistema.
class PdfMenuButton extends ConsumerStatefulWidget {
  const PdfMenuButton({
    required this.orderId,
    required this.orderNumber,
    super.key,
  });

  final String orderId;
  final int orderNumber;

  @override
  ConsumerState<PdfMenuButton> createState() => _PdfMenuButtonState();
}

class _PdfMenuButtonState extends ConsumerState<PdfMenuButton> {
  bool _busy = false;

  Future<void> _run(_Choice choice) async {
    if (_busy) return;
    final (type, action) = choice;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    messenger.showSnackBar(const SnackBar(content: Text('Preparando el PDF…')));
    try {
      final service = ref.read(pdfServiceProvider);
      if (action == _Action.view) {
        await service.view(widget.orderId, widget.orderNumber, type);
      } else {
        await service.share(widget.orderId, widget.orderNumber, type);
      }
      messenger.hideCurrentSnackBar();
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              e is StateError
                  ? 'No pudimos abrir el PDF. Probá compartirlo o instalá un visor de PDF.'
                  : apiErrorMessage(e),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(canProvider(Perm.documentsRead))) {
      return const SizedBox.shrink();
    }
    return PopupMenuButton<_Choice>(
      tooltip: 'PDF',
      enabled: !_busy,
      icon: const Icon(Icons.picture_as_pdf_outlined),
      onSelected: _run,
      itemBuilder: (context) => [
        for (final type in OrderDocument.values) ...[
          PopupMenuItem(
            value: (type, _Action.view),
            child: Text('Ver ${type.label.toLowerCase()}'),
          ),
          PopupMenuItem(
            value: (type, _Action.share),
            child: Text('Compartir ${type.label.toLowerCase()}'),
          ),
        ],
      ],
    );
  }
}
