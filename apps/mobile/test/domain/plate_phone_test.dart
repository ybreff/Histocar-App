import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/domain/phone.dart';
import 'package:gestiontm_mobile/domain/plate.dart';

import 'fixtures.dart';

void main() {
  test('matrícula: normalización y validez coinciden con el contrato', () {
    for (final c
        in (loadFixture('plate.json') as List).cast<Map<String, dynamic>>()) {
      final normalized = normalizePlate(c['input'] as String);
      expect(normalized, c['normalized'], reason: '$c');
      expect(isValidPlate(normalized), c['valid'], reason: '$c');
    }
  });

  test('teléfono: E.164 coincide con el contrato', () {
    for (final c
        in (loadFixture('phone.json') as List).cast<Map<String, dynamic>>()) {
      expect(normalizePhoneE164(c['input'] as String), c['e164'], reason: '$c');
    }
  });
}
