import 'dart:convert';
import 'dart:io';

/// Lee una fixture exportada desde `GestionTM/packages/contracts` (ver `tools/export-fixtures.mjs`).
dynamic loadFixture(String name) {
  final file = File('../../contract_fixtures/$name');
  return jsonDecode(file.readAsStringSync());
}
