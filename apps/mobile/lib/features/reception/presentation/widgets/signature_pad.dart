import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/logic/signature_model.dart';

/// Trazos de la firma. Coordenadas normalizadas 0..1: la firma no depende del tamaño de pantalla.
class SignatureController extends ChangeNotifier {
  final Strokes _strokes = [];

  Strokes get strokes => [for (final s in _strokes) List.of(s)];
  bool get isEmpty => _strokes.isEmpty;

  void start(Offset p) {
    _strokes.add([p]);
    notifyListeners();
  }

  void add(Offset p) {
    if (_strokes.isEmpty) return;
    _strokes.last.add(p);
    notifyListeners();
  }

  void undo() {
    if (_strokes.isEmpty) return;
    _strokes.removeLast();
    notifyListeners();
  }

  void clear() {
    if (_strokes.isEmpty) return;
    _strokes.clear();
    notifyListeners();
  }
}

/// Recuadro de firma a mano (dedo o lápiz). Reclama los gestos de inmediato para que dibujar no
/// desplace la pantalla.
class SignaturePad extends StatelessWidget {
  const SignaturePad({
    required this.controller,
    this.enabled = true,
    super.key,
  });

  final SignatureController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: 'Área de firma',
      hint: 'Dibujá la firma con el dedo dentro del recuadro.',
      child: AspectRatio(
        aspectRatio: signatureAspect,
        child: LayoutBuilder(
          builder: (context, c) {
            Offset norm(Offset local) => Offset(
              (local.dx / c.maxWidth).clamp(0.0, 1.0),
              (local.dy / c.maxHeight).clamp(0.0, 1.0),
            );
            return RawGestureDetector(
              gestures: {
                EagerGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      EagerGestureRecognizer
                    >(EagerGestureRecognizer.new, (_) {}),
              },
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: enabled
                    ? (e) => controller.start(norm(e.localPosition))
                    : null,
                onPointerMove: enabled
                    ? (e) => controller.add(norm(e.localPosition))
                    : null,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(
                      color: theme.colorScheme.outline,
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: ListenableBuilder(
                      listenable: controller,
                      builder: (context, _) => CustomPaint(
                        painter: _PadPainter(controller.strokes),
                        child: controller.isEmpty
                            ? Center(
                                child: Text(
                                  'Firmá acá',
                                  style: TextStyle(
                                    color: theme.colorScheme.outline,
                                    fontSize: 20,
                                  ),
                                ),
                              )
                            : const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PadPainter extends CustomPainter {
  _PadPainter(this.strokes);

  final Strokes strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 3;
    for (final s in strokes) {
      if (s.isEmpty) continue;
      if (s.length == 1) {
        canvas.drawCircle(
          Offset(s.first.dx * size.width, s.first.dy * size.height),
          1.5,
          Paint()..color = Colors.black,
        );
        continue;
      }
      final path = Path()
        ..moveTo(s.first.dx * size.width, s.first.dy * size.height);
      for (var i = 1; i < s.length; i++) {
        path.lineTo(s[i].dx * size.width, s[i].dy * size.height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_PadPainter old) => true;
}
