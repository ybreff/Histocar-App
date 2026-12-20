import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/i18n/formatters.dart';

void main() {
  _wallTimeTests();
  test('fechas en hora de Montevideo (UTC-3)', () {
    expect(formatDateTime('2026-12-05T21:30:00.000Z'), '05/12/2026 18:30');
    expect(
      formatDate('2026-12-05T01:00:00.000Z'),
      '04/12/2026',
    ); // cruza de día
  });

  test('número de orden', () {
    expect(formatWorkOrderNumber(123), 'OT-000123');
    expect(formatWorkOrderNumber(1234567), 'OT-1234567');
  });

  test('cantidades y kilometraje', () {
    expect(formatQuantity(1.5), '1,5');
    expect(formatQuantity(2), '2');
    expect(formatQuantity(0.25), '0,25');
    expect(formatMileage(123456), '123.456');
    expect(formatMileage(999), '999');
  });
}

void _wallTimeTests() {
  test('hora de pared de Montevideo <-> UTC', () {
    expect(
      workshopWallTimeToUtcIso(DateTime(2026, 12, 5, 18)),
      '2026-12-05T21:00:00.000Z',
    );
    expect(
      workshopWallTimeToUtcIso(DateTime(2026, 12, 5, 22, 30)),
      '2026-12-06T01:30:00.000Z',
    );
    expect(
      workshopWallTime('2026-12-05T21:00:00.000Z'),
      DateTime.utc(2026, 12, 5, 18),
    );
    // ida y vuelta
    const iso = '2026-03-01T03:15:00.000Z';
    expect(workshopWallTimeToUtcIso(workshopWallTime(iso)), iso);
  });

  test('atajos hoy/mañana 18:00 (hora de Montevideo)', () {
    // 2026-12-05 01:00Z = 04/12 22:00 en Montevideo -> "hoy" es el 4
    final now = DateTime.utc(2026, 12, 5, 1);
    expect(promisedAtAtSix(now), '2026-12-04T21:00:00.000Z');
    expect(promisedAtAtSix(now, addDays: 1), '2026-12-05T21:00:00.000Z');
  });
}
