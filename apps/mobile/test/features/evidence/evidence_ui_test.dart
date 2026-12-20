import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/evidence/domain/entities/upload_job.dart';
import 'package:gestiontm_mobile/features/evidence/domain/entities/evidence_entities.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_fixtures.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';
import '../../support/reception_fakes.dart';
import '../../support/upload_fakes.dart';

import 'package:gestiontm_mobile/features/evidence/domain/repositories/capture_service.dart';

const myId = 'u1'; // id del usuario de sesión en los fixtures (sessionJson)

Future<TestApp> openPhotos(
  WidgetTester tester, {
  List<Map<String, dynamic>>? items,
  List<String> permissions = technicianPermissions,
  String status = 'DIAGNOSING',
  String tab = 'Fotos',
  void Function(TestApp app)? beforePump,
}) async {
  final repo = FakeOrdersRepository(
    [order(2, status: WorkOrderStatus.tryParse(status)!)],
    detail: {
      ...orderDetailJson(number: 2, status: status),
      'allowedTransitions': <String>[],
    },
  );
  final app = TestApp(
    api: FakeAuthRepository()..onRefresh = (_) async => grant(),
    store: InMemoryRefreshTokenStore('rt'),
    repo: repo,
    permissions: permissions,
    evidence: MemoryEvidenceRepository(items),
  );
  beforePump?.call(app);
  await app.pump(tester);
  await tester.tap(find.text('OT-000002'));
  await tester.pumpAndSettle();
  // Pantalla alta y angosta (500x2000 dp): la lista perezosa construye todo y las miniaturas
  // tienen un tamaño de teléfono.
  tester.view.physicalSize = const Size(1000, 4000);
  await tester.pumpAndSettle();
  if (tab.isNotEmpty) {
    await tester.tap(find.widgetWithText(Tab, tab));
    await tester.pumpAndSettle();
  }
  return app;
}

CapturedFile photo(
  TestApp app, {
  String name = 'a.jpg',
  String mime = 'image/jpeg',
  int size = 500000,
}) {
  final path = '/app/uploads/$name';
  app.files.files[path] = size;
  return CapturedFile(
    path: path,
    fileName: name,
    mimeType: mime,
    sizeBytes: size,
  );
}

void main() {
  group('galería', () {
    testWidgets('agrupa por etapa con contador y muestra insignias', (
      tester,
    ) async {
      await openPhotos(
        tester,
        items: [
          evidenceJson('e1', stage: 'RECEPTION'),
          evidenceJson('e2', stage: 'RECEPTION', visibility: 'SHARED'),
          evidenceJson('e3', stage: 'REPAIR', status: 'PROCESSING'),
        ],
      );
      expect(find.text('Recepción (2)'), findsOneWidget);
      expect(find.text('Reparación (1)'), findsOneWidget);
      expect(find.text('Diagnóstico (0)'), findsNothing);
      expect(find.text('Procesando'), findsOneWidget);
      expect(find.text('Cliente'), findsOneWidget);
    });

    testWidgets('sin fotos: estado vacío', (tester) async {
      await openPhotos(tester, items: []);
      expect(find.text('Todavía no hay fotos'), findsOneWidget);
    });

    testWidgets('PDF se muestra como documento', (tester) async {
      await openPhotos(
        tester,
        items: [evidenceJson('p1', stage: 'DOCUMENT', mime: 'application/pdf')],
      );
      expect(find.text('Documentos (1)'), findsOneWidget);
      expect(find.text('p1.pdf'), findsOneWidget);
    });

    testWidgets('error al listar: mensaje y reintento', (tester) async {
      await openPhotos(
        tester,
        items: [],
        beforePump: (a) => a.evidence.error = const ApiException.network(),
      );
      expect(find.textContaining('No pudimos conectarnos'), findsOneWidget);
      // (el reintento relista; acá solo se verifica que el botón exista)
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets(
      'una evidencia en PROCESSING se refresca sola cada 3 s hasta quedar lista',
      (tester) async {
        final app = await openPhotos(
          tester,
          items: [evidenceJson('e1', status: 'PROCESSING')],
        );
        final before = app.evidence.listCalls;
        expect(find.text('Procesando'), findsOneWidget);
        app.evidence.items.first['status'] = 'ACTIVE';
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(app.evidence.listCalls, greaterThan(before));
        expect(find.text('Procesando'), findsNothing);
      },
    );
  });

  group('captura y subida', () {
    testWidgets(
      'la etapa por defecto sigue al estado de la orden y se puede cambiar',
      (tester) async {
        await openPhotos(tester, items: [], status: 'IN_REPAIR');
        ChoiceChip chip(String t) =>
            tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, t));
        expect(chip('Reparación').selected, isTrue);
        await tester.tap(find.widgetWithText(ChoiceChip, 'Final'));
        await tester.pump();
        expect(chip('Final').selected, isTrue);
        expect(chip('Reparación').selected, isFalse);
      },
    );

    testWidgets(
      'tomar foto: se encola con etapa/visibilidad y al terminar aparece en la galería',
      (tester) async {
        final app = await openPhotos(tester, items: [], status: 'DIAGNOSING');
        app.capture.photo = photo(app);
        app.evidence.onConfirm = (call) async {
          app.evidence.items.add(
            evidenceJson('nuevo', stage: 'DIAGNOSIS', status: 'PROCESSING'),
          );
          return EvidenceStatus.processing;
        };

        await tester.tap(find.text('Tomar foto'));
        await tester.pumpAndSettle();

        expect(app.capture.cameraCalls, 1);
        final t = app.evidence.ticketRequests.single;
        expect(t['stage'], EvidenceStage.diagnosis);
        expect(t['visibility'], EvidenceVisibility.internal);
        expect(t['mimeType'], 'image/jpeg');
        expect(app.transport.puts, hasLength(1));
        expect(app.queue.jobs, isEmpty);
        expect(
          find.text('Diagnóstico (1)'),
          findsOneWidget,
        ); // la galería se refrescó sola
      },
    );

    testWidgets('"Visible para el cliente" se aplica a lo que se sube', (
      tester,
    ) async {
      final app = await openPhotos(tester, items: [], status: 'RECEIVED');
      app.capture.photo = photo(app);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.tap(find.text('Tomar foto'));
      await tester.pumpAndSettle();
      expect(
        app.evidence.ticketRequests.single['visibility'],
        EvidenceVisibility.shared,
      );
      expect(
        app.evidence.ticketRequests.single['stage'],
        EvidenceStage.reception,
      );
    });

    testWidgets('cancelar la cámara no encola nada', (tester) async {
      final app = await openPhotos(tester, items: []);
      app.capture.photo = null;
      await tester.tap(find.text('Tomar foto'));
      await tester.pumpAndSettle();
      expect(app.evidence.ticketRequests, isEmpty);
      expect(app.queue.jobs, isEmpty);
    });

    testWidgets(
      'galería: varias fotos, un archivo no soportado se rechaza con aviso',
      (tester) async {
        final app = await openPhotos(tester, items: []);
        app.capture.gallery = [
          photo(app, name: 'a.jpg'),
          photo(app, name: 'b.png', mime: 'image/png'),
          photo(app, name: 'c.gif', mime: 'image/gif'),
        ];
        await tester.tap(find.text('Galería'));
        await tester.pumpAndSettle();
        expect(app.evidence.ticketRequests, hasLength(2));
        expect(
          find.textContaining('Ese tipo de archivo no se puede subir'),
          findsOneWidget,
        );
      },
    );

    testWidgets('cámara no disponible: aviso de permisos', (tester) async {
      final app = await openPhotos(tester, items: []);
      app.capture.error = StateError('permiso denegado');
      await tester.tap(find.text('Tomar foto'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisá los permisos'), findsOneWidget);
    });

    testWidgets(
      'sin permiso evidence.upload no hay captura ni botón de cámara',
      (tester) async {
        await openPhotos(
          tester,
          items: [],
          permissions: ['work_orders.read', 'evidence.read'],
        );
        expect(find.text('Tomar foto'), findsNothing);
        expect(find.byTooltip('Tomar foto'), findsNothing);
      },
    );

    testWidgets('botón de cámara flotante en Resumen; no en Fotos', (
      tester,
    ) async {
      final app = await openPhotos(tester, items: [], tab: 'Resumen');
      expect(find.byTooltip('Tomar foto'), findsOneWidget);
      app.capture.photo = photo(app);
      await tester.tap(find.byTooltip('Tomar foto'));
      await tester.pumpAndSettle();
      expect(app.capture.cameraCalls, 1);
      expect(app.evidence.ticketRequests, hasLength(1));

      await tester.tap(find.widgetWithText(Tab, 'Fotos'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tomar foto'), findsNothing);
    });
  });

  group('subidas pendientes', () {
    UploadJob failedJob(TestApp app) {
      app.files.files['/app/uploads/f.jpg'] = 500000;
      final j = UploadJob(
        id: 'fj',
        identity: 'u1/w1',
        orderId: 'order-2',
        path: '/app/uploads/f.jpg',
        fileName: 'f.jpg',
        mimeType: 'image/jpeg',
        sizeBytes: 500000,
        stage: EvidenceStage.repair,
        visibility: EvidenceVisibility.internal,
        createdAt: DateTime.utc(2026, 12, 5),
        status: UploadJobStatus.failed,
        errorCode: 'MAX_ATTEMPTS',
        errorMessage:
            'No pudimos subir el archivo. Revisá tu conexión y reintentá.',
      );
      app.queue.jobs[j.id] = j;
      return j;
    }

    testWidgets('una subida fallida se ve, explica y permite Reintentar', (
      tester,
    ) async {
      final app = await openPhotos(
        tester,
        items: [],
        beforePump: (a) => failedJob(a),
      );
      expect(find.text('No se subió'), findsOneWidget);
      expect(find.textContaining('1 foto no se pudo subir'), findsOneWidget);

      await tester.tap(find.text('No se subió'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Revisá tu conexión y reintentá'),
        findsOneWidget,
      );
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(app.transport.puts, hasLength(1));
      expect(app.queue.jobs, isEmpty);
    });

    testWidgets('Descartar elimina la subida fallida', (tester) async {
      final app = await openPhotos(
        tester,
        items: [],
        beforePump: (a) => failedJob(a),
      );
      await tester.tap(find.text('No se subió'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(app.queue.jobs, isEmpty);
      expect(find.text('No se subió'), findsNothing);
    });

    testWidgets('una subida pendiente de OTRO usuario no se muestra', (
      tester,
    ) async {
      await openPhotos(
        tester,
        items: [],
        beforePump: (a) {
          a.queue.jobs['x'] = UploadJob(
            id: 'x',
            identity: 'otro/otro',
            orderId: 'order-2',
            path: '/p',
            fileName: 'x.jpg',
            mimeType: 'image/jpeg',
            sizeBytes: 1,
            stage: EvidenceStage.repair,
            visibility: EvidenceVisibility.internal,
            createdAt: DateTime.utc(2026, 12, 5),
          );
        },
      );
      expect(find.text('Subidas en curso'), findsNothing);
    });

    testWidgets('indicador "Subiendo…" mientras hay una subida activa', (
      tester,
    ) async {
      final app = await openPhotos(tester, items: [], tab: 'Resumen');
      app.capture.photo = photo(app);
      // El PUT no termina hasta que se libere: el indicador debe verse.
      final gate = Completer<void>();
      app.transport.handler = (_, _, _) => gate.future;
      await tester.tap(find.byTooltip('Tomar foto'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Subiendo 1 foto…'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Subiendo'), findsNothing);
    });
  });

  group('selección y visor', () {
    testWidgets('selección múltiple + Compartir: llama a bulk y omite PDF', (
      tester,
    ) async {
      final app = await openPhotos(
        tester,
        items: [
          evidenceJson('e1'),
          evidenceJson('e2'),
          evidenceJson('p1', stage: 'DOCUMENT', mime: 'application/pdf'),
        ],
        permissions: [...technicianPermissions],
      );
      await tester.longPress(find.byKey(const ValueKey('e1')));
      await tester.pump();
      expect(find.text('1 seleccionadas'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('e2')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('p1')));
      await tester.pump();
      expect(find.text('3 seleccionadas'), findsOneWidget);

      await tester.tap(find.text('Compartir'));
      await tester.pumpAndSettle();
      expect(app.evidence.calls, contains('bulk:e1,e2:SHARED'));
      expect(find.textContaining('Los PDF son internos'), findsOneWidget);
      expect(find.text('Cliente'), findsNWidgets(2));
      expect(find.textContaining('seleccionadas'), findsNothing);
    });

    testWidgets('visor: abre, cambia visibilidad, edita descripción', (
      tester,
    ) async {
      final app = await openPhotos(
        tester,
        items: [evidenceJson('e1'), evidenceJson('e2')],
      );
      await tester.tap(find.byKey(const ValueKey('e1')));
      await tester.pumpAndSettle();
      expect(find.text('1 de 2'), findsOneWidget);

      await tester.tap(find.byTooltip('Compartir con el cliente'));
      await tester.pumpAndSettle();
      expect(app.evidence.calls, contains('update:e1:SHARED:'));
      expect(find.byTooltip('Dejar interna'), findsOneWidget);

      await tester.tap(find.text('Agregar descripción'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Rótula rota');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(app.evidence.calls, contains('update:e1:null:Rótula rota'));
      expect(find.text('Rótula rota'), findsOneWidget);
    });

    testWidgets('visor: el autor puede eliminar dentro de las 24 h', (
      tester,
    ) async {
      final app = await openPhotos(
        tester,
        items: [
          evidenceJson('e1', by: myId),
          evidenceJson('e2'),
        ],
      );
      await tester.tap(find.byKey(const ValueKey('e1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();
      expect(app.evidence.calls, contains('delete:e1'));
    });

    testWidgets(
      'visor: NO puede eliminar fotos ajenas ni propias de hace más de 24 h',
      (tester) async {
        final old = DateTime.now()
            .toUtc()
            .subtract(const Duration(hours: 30))
            .toIso8601String();
        await openPhotos(
          tester,
          items: [
            evidenceJson('ajena', by: 'otro'),
            evidenceJson('vieja', by: myId, at: old),
          ],
        );
        await tester.tap(find.byKey(const ValueKey('ajena')));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Eliminar'), findsNothing);
        await tester.pageBackOrPop();
        await tester.tap(find.byKey(const ValueKey('vieja')));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Eliminar'), findsNothing);
      },
    );

    testWidgets('visor: un administrador (delete_any) elimina fotos ajenas', (
      tester,
    ) async {
      final app = await openPhotos(
        tester,
        items: [evidenceJson('ajena', by: 'otro')],
        permissions: [...technicianPermissions, 'evidence.delete_any'],
      );
      await tester.tap(find.byKey(const ValueKey('ajena')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();
      expect(app.evidence.calls, contains('delete:ajena'));
    });
  });

  group('bloqueos de la orden', () {
    testWidgets('recepción firmada: no se eliminan las fotos de Ingreso', (
      tester,
    ) async {
      await openPhotos(
        tester,
        items: [
          evidenceJson('ingreso', stage: 'RECEPTION', by: myId),
          evidenceJson('trabajo', stage: 'REPAIR', by: myId),
        ],
        beforePump: (app) => app.reception.live = receptionJson(signed: true),
      );
      await tester.tap(find.byKey(const ValueKey('ingreso')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Eliminar'), findsNothing);
      await tester.pageBackOrPop();
      // Las de otras etapas siguen pudiéndose borrar.
      await tester.tap(find.byKey(const ValueKey('trabajo')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Eliminar'), findsOneWidget);
    });

    testWidgets(
      'recepción firmada: la etapa Recepción no se elige y se avisa',
      (tester) async {
        await openPhotos(
          tester,
          items: [],
          status: 'RECEIVED', // por defecto sacaría la foto en Recepción
          beforePump: (app) => app.reception.live = receptionJson(signed: true),
        );
        expect(
          find.text(
            'La recepción ya está firmada: no se pueden agregar fotos de Ingreso.',
          ),
          findsOneWidget,
        );
        final chip = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, 'Recepción'),
        );
        expect(chip.onSelected, isNull);
        // La etapa efectiva pasa a Diagnóstico.
        final diagnosis = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, 'Diagnóstico'),
        );
        expect(diagnosis.selected, isTrue);
      },
    );

    testWidgets('recepción sin firmar: la etapa Recepción se puede elegir', (
      tester,
    ) async {
      await openPhotos(tester, items: [], status: 'RECEIVED');
      expect(find.textContaining('ya está firmada'), findsNothing);
      final chip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Recepción'),
      );
      expect(chip.onSelected, isNotNull);
      expect(chip.selected, isTrue);
    });

    testWidgets('orden entregada: nadie elimina fotos (ni delete_any)', (
      tester,
    ) async {
      await openPhotos(
        tester,
        status: 'DELIVERED',
        items: [evidenceJson('e1', by: myId)],
        permissions: [...technicianPermissions, 'evidence.delete_any'],
      );
      await tester.tap(find.byKey(const ValueKey('e1')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Eliminar'), findsNothing);
    });
  });
}

extension on WidgetTester {
  Future<void> pageBackOrPop() async {
    await binding.handlePopRoute();
    await pumpAndSettle();
  }
}
