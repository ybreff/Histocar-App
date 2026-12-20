/// Formatos de la app. Zona fija America/Montevideo (UTC-3, sin horario de verano), igual que el
/// panel web (`apps/web/src/lib/dates.ts`). TODO(Plan/00 §14.7): usar `Workshop.timezone`.
const Duration _montevideoOffset = Duration(hours: -3);

DateTime toWorkshopTime(DateTime instant) =>
    instant.toUtc().add(_montevideoOffset);

String _two(int n) => n.toString().padLeft(2, '0');

/// `2026-12-05T21:30:00.000Z` -> `05/12/2026 18:30`.
String formatDateTime(String iso) {
  final d = toWorkshopTime(DateTime.parse(iso));
  return '${_two(d.day)}/${_two(d.month)}/${d.year} ${_two(d.hour)}:${_two(d.minute)}';
}

/// `2026-12-05T21:30:00.000Z` -> `05/12/2026`.
String formatDate(String iso) {
  final d = toWorkshopTime(DateTime.parse(iso));
  return '${_two(d.day)}/${_two(d.month)}/${d.year}';
}

/// `123` -> `OT-000123`.
String formatWorkOrderNumber(int n) => 'OT-${n.toString().padLeft(6, '0')}';

/// Cantidades con hasta 2 decimales y coma: `1.5` -> `1,5`, `2.0` -> `2`.
String formatQuantity(num q) {
  final s = q.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return s.replaceAll('.', ',');
}

/// Kilometraje con separador de miles: `123456` -> `123.456`.
String formatMileage(int km) =>
    km.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

/// Inversa de [toWorkshopTime]: hora de pared de Montevideo -> instante UTC en ISO 8601.
/// `DateTime(2026, 12, 5, 18)` -> `2026-12-05T21:00:00.000Z`.
String workshopWallTimeToUtcIso(DateTime wall) => DateTime.utc(
  wall.year,
  wall.month,
  wall.day,
  wall.hour,
  wall.minute,
).subtract(_montevideoOffset).toIso8601String();

/// Hora de pared de Montevideo de un instante ISO (para precargar un selector de fecha y hora).
DateTime workshopWallTime(String iso) => toWorkshopTime(DateTime.parse(iso));

/// Hoy/mañana a las 18:00 (hora de Montevideo), como los atajos del panel web.
String promisedAtAtSix(DateTime nowUtc, {int addDays = 0}) {
  final wall = toWorkshopTime(nowUtc).add(Duration(days: addDays));
  return workshopWallTimeToUtcIso(
    DateTime(wall.year, wall.month, wall.day, 18),
  );
}
