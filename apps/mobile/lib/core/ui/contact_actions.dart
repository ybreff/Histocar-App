import 'package:url_launcher/url_launcher.dart';

/// Llamar por teléfono (`tel:`). Devuelve false si el dispositivo no puede.
Future<bool> callPhone(String e164) =>
    launchUrl(Uri(scheme: 'tel', path: e164));

/// Abre WhatsApp con el cliente (`wa.me/<dígitos>`).
Future<bool> openWhatsApp(String e164, {String? text}) {
  final digits = e164.replaceAll(RegExp(r'\D'), '');
  return launchUrl(
    Uri.https('wa.me', '/$digits', {'text': ?text}),
    mode: LaunchMode.externalApplication,
  );
}
