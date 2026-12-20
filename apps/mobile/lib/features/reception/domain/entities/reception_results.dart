import 'reception_model.dart';

class SaveResult {
  const SaveResult({required this.reception, required this.warnings});

  final Reception reception;

  /// `MILEAGE_DECREASED` si el km es menor a la última lectura (se guarda igual).
  final List<String> warnings;

  bool get mileageDecreased => warnings.contains('MILEAGE_DECREASED');
}

class SignatureUploadTicket {
  const SignatureUploadTicket({
    required this.uploadUrl,
    required this.headers,
    required this.expiresAt,
  });

  final String uploadUrl;
  final Map<String, String> headers;
  final DateTime expiresAt;
}
