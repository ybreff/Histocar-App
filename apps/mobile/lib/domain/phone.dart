/// Teléfono E.164. Espejo de `contracts/src/common/phone.ts` (país por defecto: Uruguay, 598).
final RegExp e164Pattern = RegExp(r'^\+[1-9][0-9]{7,14}$');

const String defaultCallingCode = '598';

/// Normaliza a E.164 o devuelve `null` si no es un número creíble.
String? normalizePhoneE164(
  String input, {
  String callingCode = defaultCallingCode,
}) {
  final trimmed = input.trim();
  final plusPrefix = RegExp(r'^[\s(]*\+');
  final hasPlus = plusPrefix.hasMatch(trimmed);
  final body = hasPlus ? trimmed.replaceFirst(plusPrefix, '') : trimmed;
  if (body.isEmpty || !RegExp(r'^[0-9\s\-.()]+$').hasMatch(body)) return null;
  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;

  final String e164;
  if (hasPlus) {
    e164 = '+$digits';
  } else if (digits.startsWith('00')) {
    e164 = '+${digits.substring(2)}';
  } else if (callingCode == defaultCallingCode) {
    e164 = _uruguayNational(digits);
  } else {
    final national = digits.startsWith(callingCode)
        ? digits.substring(callingCode.length)
        : digits;
    e164 = '+$callingCode${national.replaceFirst(RegExp(r'^0+'), '')}';
  }
  if (!e164Pattern.hasMatch(e164)) return null;
  // Uruguay: exactamente 8 dígitos nacionales que empiezan en 2, 4 o 9.
  final uruguayInvalid =
      e164.startsWith('+598') &&
      !RegExp(r'^\+598[249][0-9]{7}$').hasMatch(e164);
  if (uruguayInvalid) {
    return null;
  }
  return e164;
}

String _uruguayNational(String digits) {
  if (digits.startsWith('598') && digits.length == 11) return '+$digits';
  final national = digits.length == 9 && digits.startsWith('0')
      ? digits.substring(1)
      : digits;
  return '+598$national';
}

bool isValidPhone(String input, {String callingCode = defaultCallingCode}) =>
    normalizePhoneE164(input, callingCode: callingCode) != null;
