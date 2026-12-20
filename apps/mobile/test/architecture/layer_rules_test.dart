import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Reglas de dependencia de la arquitectura (ver `docs/ARCHITECTURE.md`).
///
/// ```
/// presentation ──▶ domain ◀── data
///      │                        │
///      └──── app/di (solo handles de providers)
/// ```
///
/// - `domain` no conoce a `data`, `presentation`, `app` ni a frameworks de infraestructura.
/// - `data` implementa los contratos de `domain`; no conoce `presentation` ni `app`.
/// - `presentation` consume `domain` y los providers de `app/di`; nunca importa `data`.
/// - `core` es transversal: no conoce a `features` ni a `app`.
void main() {
  final libDir = Directory('lib');
  final files = libDir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
      .toList();

  final importRe = RegExp(
    r'''^(?:import|export)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );

  /// Capa de un archivo de `lib`: `domain`, `data`, `presentation`, `core`, `app`, `shared`.
  String layerOf(String path) {
    final parts = p.split(path);
    if (parts.length >= 3 && parts[0] == 'lib') {
      if (parts[1] == 'features' && parts.length >= 5) return parts[3];
      if (parts[1] == 'core') return 'core';
      if (parts[1] == 'app') return 'app';
      if (parts[1] == 'domain') return 'shared';
    }
    return 'other';
  }

  String? featureOf(String path) {
    final parts = p.split(path);
    return parts.length >= 3 && parts[1] == 'features' ? parts[2] : null;
  }

  List<({String file, String uri, String target})> importsOf(File f) {
    final src = f.readAsStringSync();
    final out = <({String file, String uri, String target})>[];
    for (final m in importRe.allMatches(src)) {
      final uri = m.group(1)!;
      String target;
      if (uri.startsWith('package:gestiontm_mobile/')) {
        target = p.join(
          'lib',
          uri.substring('package:gestiontm_mobile/'.length),
        );
      } else if (uri.startsWith('package:') || uri.startsWith('dart:')) {
        target = uri;
      } else {
        target = p.normalize(p.join(p.dirname(f.path), uri));
      }
      out.add((file: f.path, uri: uri, target: target));
    }
    return out;
  }

  /// Paquetes/librerías prohibidas en `domain` (infraestructura y UI).
  const forbiddenInDomain = [
    'package:dio/',
    'package:drift',
    'package:flutter_riverpod/',
    'package:flutter/material.dart',
    'package:flutter/widgets.dart',
    'package:flutter/services.dart',
    'package:flutter/gestures.dart',
    'package:material_ui/',
    'package:go_router/',
    'package:flutter_secure_storage/',
    'package:connectivity_plus/',
    'package:image_picker/',
    'package:flutter_image_compress/',
    'package:local_auth/',
    'package:share_plus/',
    'package:url_launcher/',
    'package:open_filex/',
    'package:path_provider/',
    'dart:io',
  ];

  const forbiddenInPresentation = [
    'package:dio/',
    'package:drift',
    'package:flutter_secure_storage/',
    'package:connectivity_plus/',
    'package:image_picker/',
    'package:flutter_image_compress/',
    'package:local_auth/',
  ];

  test('las reglas de capas se cumplen en todo lib/', () {
    final violations = <String>[];

    for (final f in files) {
      final layer = layerOf(f.path);
      final feature = featureOf(f.path);
      for (final i in importsOf(f)) {
        final t = i.target;
        final tl = t.startsWith('lib/') ? layerOf(t) : null;
        final tf = t.startsWith('lib/') ? featureOf(t) : null;
        void bad(String why) => violations.add('${f.path}: $why → ${i.uri}');

        switch (layer) {
          case 'domain' || 'shared':
            if (forbiddenInDomain.any(t.startsWith)) {
              bad('domain no puede usar infraestructura/UI');
            }
            if (t.startsWith('lib/')) {
              final ok =
                  tl == 'domain' ||
                  tl == 'shared' ||
                  t.startsWith('lib/core/error/') ||
                  t.startsWith('lib/core/utils/') ||
                  t.startsWith('lib/core/i18n/');
              if (!ok) {
                bad('domain solo depende de domain/core(error|utils|i18n)');
              }
            }
          case 'data':
            if (t.startsWith('lib/')) {
              if (tl == 'presentation' || tl == 'app') {
                bad('data no puede depender de presentation/app');
              }
              if (tl == 'data' && tf != feature) {
                bad('data no puede depender de la capa data de otra feature');
              }
            }
          case 'presentation':
            if (forbiddenInPresentation.any(t.startsWith)) {
              bad('presentation no puede usar infraestructura directamente');
            }
            if (t.startsWith('lib/') && tl == 'data') {
              bad(
                'presentation no puede importar data (usar providers de app/di)',
              );
            }
          case 'core':
            if (t.startsWith('lib/features/') || t.startsWith('lib/app/')) {
              bad('core no puede depender de features/app');
            }
        }
      }
    }

    expect(violations, isEmpty, reason: '\n${violations.join('\n')}');
  });
}
