import 'dart:convert';
import 'dart:io';

/// Lee una fixture exportada desde `GestionTM/packages/contracts` (ver `tools/export-fixtures.mjs`).
dynamic loadFixture(String name) =>
    jsonDecode(File('../../contract_fixtures/$name').readAsStringSync());
