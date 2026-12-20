/// Matrícula/patente. Espejo de `contracts/src/common/plate.ts`.
final RegExp platePattern = RegExp(r'^[A-Z0-9]{3,10}$');

/// Mayúsculas y sin espacios, guiones ni puntos: `"saa-1234"` -> `"SAA1234"`.
String normalizePlate(String input) =>
    input.toUpperCase().replaceAll(RegExp(r'[\s\-.]'), '');

/// ¿La matrícula, ya normalizada, es aceptable?
bool isValidPlate(String normalized) => platePattern.hasMatch(normalized);
