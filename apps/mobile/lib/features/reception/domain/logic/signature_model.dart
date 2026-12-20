import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import '../entities/reception_model.dart';

/// Relación ancho/alto del recuadro de firma y del PNG exportado (800×300).
const signatureAspect = 8 / 3;
const signatureStartWidthPx = 800;

/// Trazos en coordenadas normalizadas 0..1 (x sobre el ancho, y sobre el alto), así la firma no
/// depende del tamaño de pantalla.
typedef Strokes = List<List<Offset>>;

enum SignatureCheck {
  ok,

  /// Sin trazos.
  blank,

  /// Un toque o un garabato mínimo: < 6 puntos o recorrido < 15 % del ancho.
  tooShort,
}

const signatureMinPoints = 6;
const signatureMinLengthRatio = 0.15;

int signaturePointCount(Strokes strokes) =>
    strokes.fold(0, (n, s) => n + s.length);

/// Largo total del recorrido, medido en anchos del recuadro.
double signaturePathLength(Strokes strokes, {double aspect = signatureAspect}) {
  var total = 0.0;
  for (final s in strokes) {
    for (var i = 1; i < s.length; i++) {
      final dx = s[i].dx - s[i - 1].dx;
      final dy =
          (s[i].dy - s[i - 1].dy) /
          aspect; // y normalizada sobre el alto -> unidades de ancho
      total += sqrt(dx * dx + dy * dy);
    }
  }
  return total;
}

SignatureCheck checkSignature(
  Strokes strokes, {
  double aspect = signatureAspect,
}) {
  final points = signaturePointCount(strokes);
  if (points == 0) return SignatureCheck.blank;
  if (points < signatureMinPoints) return SignatureCheck.tooShort;
  if (signaturePathLength(strokes, aspect: aspect) < signatureMinLengthRatio) {
    return SignatureCheck.tooShort;
  }
  return SignatureCheck.ok;
}

class SignatureExportException implements Exception {
  const SignatureExportException(this.message);

  final String message;

  @override
  String toString() => 'SignatureExportException($message)';
}

/// Reduce el ancho un 25 % por intento hasta que el PNG entre en [maxBytes] (el servidor rechaza
/// más de 300 KB) sin bajar de [signatureMinSidePx] por lado.
Future<Uint8List> shrinkUntilFits(
  Future<Uint8List> Function(int widthPx) render, {
  double aspect = signatureAspect,
  int startWidth = signatureStartWidthPx,
  int maxBytes = signatureMaxBytes,
}) async {
  var width = startWidth;
  while (true) {
    final height = (width / aspect).round();
    if (width < signatureMinSidePx || height < signatureMinSidePx) {
      throw const SignatureExportException(
        'La firma no entra en el tamaño permitido.',
      );
    }
    final bytes = await render(width);
    if (bytes.length <= maxBytes) return bytes;
    width = (width * 0.75).floor();
  }
}

/// Dibuja la firma sobre fondo blanco opaco, trazo negro, y la codifica a PNG de [widthPx] de ancho.
Future<Uint8List> renderSignaturePng(
  Strokes strokes,
  int widthPx, {
  double aspect = signatureAspect,
}) async {
  final w = widthPx.toDouble();
  final h = w / aspect;
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()..color = const Color(0xFFFFFFFF),
  );
  final paint = Paint()
    ..color = const Color(0xFF000000)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = max(2.0, w * 0.005);
  for (final s in strokes) {
    if (s.isEmpty) continue;
    if (s.length == 1) {
      canvas.drawCircle(
        Offset(s.first.dx * w, s.first.dy * h),
        paint.strokeWidth / 2,
        paint..style = PaintingStyle.fill,
      );
      paint.style = PaintingStyle.stroke;
      continue;
    }
    final path = Path()..moveTo(s.first.dx * w, s.first.dy * h);
    for (var i = 1; i < s.length - 1; i++) {
      final mid = Offset(
        (s[i].dx + s[i + 1].dx) / 2 * w,
        (s[i].dy + s[i + 1].dy) / 2 * h,
      );
      path.quadraticBezierTo(s[i].dx * w, s[i].dy * h, mid.dx, mid.dy);
    }
    path.lineTo(s.last.dx * w, s.last.dy * h);
    canvas.drawPath(path, paint);
  }
  final image = await recorder.endRecording().toImage(widthPx, h.round());
  final data = await image.toByteData(format: ImageByteFormat.png);
  image.dispose();
  if (data == null) {
    throw const SignatureExportException('No se pudo generar la imagen.');
  }
  return data.buffer.asUint8List();
}
