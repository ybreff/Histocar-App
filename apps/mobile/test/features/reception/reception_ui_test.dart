import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/reception/domain/repositories/reception_draft_store.dart';
import 'package:gestiontm_mobile/features/reception/domain/entities/reception_draft.dart';
import 'package:gestiontm_mobile/features/reception/presentation/widgets/signature_pad.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_fixtures.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';
import '../../support/reception_fakes.dart';

const writer = [...technicianPermissions, 'reception.write'];

/// Abre la pestaña "Recepción" de una orden con los permisos indicados.
Future<TestApp> openReception(
  WidgetTester tester, {
  Map<String, dynamic>? reception,
  List<String> permissions = writer,
  String role = 'RECEPTIONIST',
  String status = 'RECEIVED',
  void Function(TestApp app)? beforePump,
}) async {
  final repo = FakeOrdersRepository(
    [order(2, status: WorkOrderStatus.tryParse(status)!)],
    detail: {
      ...orderDetailJson(number: 2, status: status),
      'allowedTransitions': <String>[],
      'customer': {
        'id': 'c1',
        'fullName': 'Juan Gómez',
        'phone': '+59899123456',
      },
    },
  );
  final app = TestApp(
    api: FakeAuthRepository()..onRefresh = (_) async => grant(),
    store: InMemoryRefreshTokenStore('rt'),
    repo: repo,
    permissions: permissions,
    role: role,
    reception: FakeReceptionRepository(reception),
  );
  beforePump?.call(app);
  await app.pump(tester);
  await tester.tap(find.text('OT-000002'));
  await tester.pumpAndSettle();
  tester.view.physicalSize = const Size(
    1000,
    10000,
  ); // todo el formulario dentro de la pantalla
  await tester.pumpAndSettle();
  if (permissions.contains('reception.read')) {
    await tester.ensureVisible(find.widgetWithText(Tab, 'Recepción'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Recepción'));
    await tester.pumpAndSettle();
  }
  return app;
}

Future<void> drawSignature(WidgetTester t) async {
  final rect = t.getRect(find.byType(SignaturePad));
  final g = await t.startGesture(
    rect.topLeft + Offset(rect.width * 0.1, rect.height * 0.5),
  );
  for (var i = 1; i <= 20; i++) {
    await g.moveTo(
      rect.topLeft +
          Offset(
            rect.width * (0.1 + 0.04 * i),
            rect.height * (0.5 + (i.isEven ? 0.2 : -0.2)),
          ),
    );
  }
  await g.up();
  await t.pump();
}

Finder field(String label) => find.widgetWithText(TextField, label);

void main() {
  group('registrar', () {
    testWidgets('sin recepción: invita a registrarla y abre el editor', (
      tester,
    ) async {
      await openReception(tester);
      expect(find.text('Todavía no se registró la recepción'), findsOneWidget);
      expect(find.text('Recepción: pendiente'), findsOneWidget);
      await tester.tap(find.text('Registrar recepción'));
      await tester.pumpAndSettle();
      expect(find.text('Checklist de ingreso'), findsWidgets);
      expect(find.text('Todavía no guardaste'), findsOneWidget);
    });

    testWidgets(
      'completar todo y guardar: PUT con If-Match 0 y cuerpo completo',
      (tester) async {
        final app = await openReception(tester);
        await tester.tap(find.text('Registrar recepción'));
        await tester.pumpAndSettle();

        await tester.enterText(field('Kilometraje (km)'), '120000');
        await tester.enterText(
          field('Objetos dentro del vehículo'),
          'Cargador',
        );
        await tester.pump();
        await tester.tap(find.widgetWithText(ChoiceChip, '1/2'));
        await tester.pump();
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('check-luces')),
            matching: find.widgetWithText(ChoiceChip, 'Atención'),
          ),
        );
        await tester.pump();
        await tester.enterText(field('Nota sobre Luces'), 'Falta una');
        await tester.tap(find.text('Marcar lo pendiente como Bien'));
        await tester.pump();
        expect(find.text('15 de 15 revisados'), findsOneWidget);

        await tester.tap(find.text('Frente'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Abolladura'));
        await tester.enterText(
          find.widgetWithText(TextField, 'Detalle'),
          'Paragolpes',
        );
        await tester.tap(find.text('Agregar daño'));
        await tester.pumpAndSettle();
        expect(find.text('Frente: Abolladura'), findsOneWidget);
        expect(find.text('Paragolpes'), findsOneWidget);

        expect(find.text('Hay cambios sin guardar'), findsOneWidget);

        await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
        await tester.pumpAndSettle();

        final save = app.reception.calls.singleWhere((c) => c['op'] == 'save');
        expect(save['version'], 0);
        final body = save['body'] as Map<String, Object?>;
        expect(body['mileage'], 120000);
        expect(body['fuelLevel'], 4);
        expect(body['belongings'], 'Cargador');
        final checklist = body['checklist'] as List;
        expect(checklist, hasLength(15));
        expect(checklist.first, {
          'key': 'luces',
          'state': 'ATTENTION',
          'note': 'Falta una',
        });
        expect(body['damages'], [
          {'zone': 'FRONT', 'type': 'DENT', 'note': 'Paragolpes'},
        ]);
        expect(find.text('Recepción guardada'), findsOneWidget);
        expect(find.text('Todo guardado'), findsOneWidget);
        expect(find.text('Recepción: borrador'), findsOneWidget);
        final sign = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Firma del cliente'),
        );
        expect(sign.onPressed, isNotNull);
      },
    );

    testWidgets('kilometraje menor a la última lectura: avisa pero guarda', (
      tester,
    ) async {
      final app = await openReception(tester);
      app.reception.nextWarnings = ['MILEAGE_DECREASED'];
      await tester.tap(find.text('Registrar recepción'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Kilometraje (km)'), '10');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('menor que la última lectura'),
        findsOneWidget,
      );
    });

    testWidgets(
      'el kilometraje solo admite dígitos y los textos largos bloquean Guardar',
      (tester) async {
        final app = await openReception(tester);
        await tester.tap(find.text('Registrar recepción'));
        await tester.pumpAndSettle();
        await tester.enterText(field('Kilometraje (km)'), '12ab3');
        await tester.pump();
        expect(
          tester.widget<TextField>(field('Kilometraje (km)')).controller!.text,
          '123',
        );

        await tester.enterText(
          field('Objetos dentro del vehículo'),
          'a' * 1001,
        );
        await tester.pump();
        expect(find.text('Usá como máximo 1000 caracteres.'), findsOneWidget);
        final save = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Guardar'),
        );
        expect(save.onPressed, isNull);
        expect(app.reception.calls.where((c) => c['op'] == 'save'), isEmpty);
      },
    );

    testWidgets(
      'tocar de nuevo un estado lo deja "sin registrar"; quitar un daño lo elimina',
      (tester) async {
        await openReception(tester);
        await tester.tap(find.text('Registrar recepción'));
        await tester.pumpAndSettle();
        final bien = find.descendant(
          of: find.byKey(const ValueKey('check-radio')),
          matching: find.widgetWithText(ChoiceChip, 'Bien'),
        );
        await tester.tap(bien);
        await tester.pump();
        expect(find.text('1 de 15 revisados'), findsOneWidget);
        await tester.tap(bien);
        await tester.pump();
        expect(find.text('0 de 15 revisados'), findsOneWidget);

        await tester.tap(find.text('Techo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Agregar daño'));
        await tester.pumpAndSettle();
        expect(find.text('Techo: Rayón'), findsOneWidget);
        await tester.tap(find.byTooltip('Quitar el daño: Techo, Rayón'));
        await tester.pump();
        expect(find.text('Sin daños registrados.'), findsOneWidget);
      },
    );
  });

  group('conflictos y borrador local', () {
    final existing = receptionJson(
      version: 3,
      mileage: 1000,
      belongings: 'a',
      checklist: [],
    );

    testWidgets(
      '412: Recargar trae lo nuevo y conserva lo que el usuario tocó',
      (tester) async {
        final app = await openReception(tester, reception: existing);
        await tester.enterText(
          field('Objetos dentro del vehículo'),
          'Mi texto',
        );
        await tester.pump();
        app.reception.nextError = recError(412, 'PRECONDITION_FAILED');
        // Otra persona cambió el km y guardó.
        app.reception.live = {
          ...app.reception.live,
          'mileage': 5000,
          'version': 9,
        };
        await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('La recepción cambió mientras la editabas'),
          findsOneWidget,
        );

        await tester.tap(find.text('Recargar'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(field('Kilometraje (km)')).controller!.text,
          '5000',
        ); // sin tocar
        expect(
          tester
              .widget<TextField>(field('Objetos dentro del vehículo'))
              .controller!
              .text,
          'Mi texto',
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
        await tester.pumpAndSettle();
        expect(
          app.reception.calls.where((c) => c['op'] == 'save').last['version'],
          9,
        );
      },
    );

    testWidgets('409 ya firmada: al recargar pasa a solo lectura', (
      tester,
    ) async {
      final app = await openReception(tester, reception: existing);
      await tester.enterText(field('Objetos dentro del vehículo'), 'x');
      await tester.pump();
      app.reception.nextError = recError(409, 'RECEPTION_ALREADY_SIGNED');
      app.reception.live = receptionJson(version: 4, signed: true);
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ya está firmada'), findsOneWidget);
      await tester.tap(find.text('Recargar'));
      await tester.pumpAndSettle();
      expect(find.text('Acta firmada'), findsOneWidget);
      expect(find.text('Guardar'), findsNothing);
    });

    testWidgets(
      'autoguarda un borrador local (no en el servidor) y lo borra al descartar',
      (tester) async {
        final app = await openReception(tester, reception: existing);
        await tester.enterText(
          field('Objetos dentro del vehículo'),
          'Borrador',
        );
        await tester.pump(const Duration(milliseconds: 700));
        expect(app.drafts.drafts, hasLength(1));
        final stored = app.drafts.drafts.values.single;
        expect(stored.draft.belongings, 'Borrador');
        expect(stored.baseVersion, 3);
        expect(app.reception.calls.where((c) => c['op'] == 'save'), isEmpty);

        await tester.tap(find.text('Descartar cambios'));
        await tester.pump(const Duration(milliseconds: 700));
        expect(app.drafts.drafts, isEmpty);
        expect(
          tester
              .widget<TextField>(field('Objetos dentro del vehículo'))
              .controller!
              .text,
          'a',
        );
      },
    );

    testWidgets('un borrador guardado abre el editor directo y se restaura', (
      tester,
    ) async {
      await openReception(
        tester,
        beforePump: (app) {
          app.drafts.drafts['u1/w1|order-2'] = const StoredReceptionDraft(
            draft: ReceptionDraft(mileage: '777', belongings: 'Restaurado'),
            baseline: ReceptionDraft(),
            baseVersion: 0,
          );
        },
      );
      expect(
        find.text('Registrar recepción'),
        findsNothing,
      ); // no hace falta el botón
      expect(
        tester.widget<TextField>(field('Kilometraje (km)')).controller!.text,
        '777',
      );
      expect(
        tester
            .widget<TextField>(field('Objetos dentro del vehículo'))
            .controller!
            .text,
        'Restaurado',
      );
      expect(find.text('Hay cambios sin guardar'), findsOneWidget);
    });

    testWidgets('al salir con cambios sin guardar pide confirmar', (
      tester,
    ) async {
      await openReception(tester, reception: existing);
      await tester.enterText(field('Objetos dentro del vehículo'), 'Algo');
      await tester.pump(); // el aviso se aplica al terminar el frame...
      await tester.pump(); // ...y la pantalla lo recoge en el siguiente
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Cambios sin guardar'), findsOneWidget);
    });
  });

  group('firma del cliente', () {
    final saved = receptionJson(version: 3, mileage: 1000, checklist: []);

    Future<TestApp> openSignature(WidgetTester tester) async {
      final app = await openReception(tester, reception: saved);
      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Firma del cliente'),
      );
      await tester.pumpAndSettle();
      return app;
    }

    testWidgets('firma deshabilitada si hay cambios sin guardar', (
      tester,
    ) async {
      await openReception(tester, reception: saved);
      await tester.enterText(field('Objetos dentro del vehículo'), 'x');
      await tester.pump();
      final sign = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Firma del cliente'),
      );
      expect(sign.onPressed, isNull);
    });

    testWidgets('valida nombre, trazo y confirmación antes de firmar', (
      tester,
    ) async {
      final app = await openSignature(tester);
      expect(
        tester
            .widget<TextField>(field('Nombre de quien firma'))
            .controller!
            .text,
        'Juan Gómez',
      );
      await tester.enterText(field('Nombre de quien firma'), 'J');
      await tester.tap(find.text('Firmar y finalizar'));
      await tester.pump();
      expect(find.textContaining('al menos 2 letras'), findsOneWidget);
      expect(find.text('Dibujá la firma en el recuadro.'), findsOneWidget);
      expect(
        find.text('Marcá la confirmación para poder firmar.'),
        findsOneWidget,
      );
      expect(app.reception.calls.where((c) => c['op'] == 'sign'), isEmpty);

      // Un toque no alcanza.
      final rect = tester.getRect(find.byType(SignaturePad));
      await tester.tapAt(rect.center);
      await tester.pump();
      await tester.tap(find.text('Firmar y finalizar'));
      await tester.pump();
      expect(find.textContaining('La firma es muy corta'), findsOneWidget);
    });

    testWidgets(
      'firmar: sube el PNG, registra la firma con la versión vista y limpia el temporal',
      (tester) async {
        final app = await openSignature(tester);
        await drawSignature(tester);
        await tester.tap(find.byType(Checkbox));
        await tester.pump();
        await tester.tap(find.text('Firmar y finalizar'));
        await tester.pumpAndSettle();

        expect(app.exporter.exported, hasLength(1));
        expect(app.exporter.exported.single, isNotEmpty);
        expect(
          app.reception.calls.map((c) => c['op']),
          containsAllInOrder(['ticket', 'sign']),
        );
        expect(
          app.reception.calls.firstWhere((c) => c['op'] == 'ticket')['size'],
          4321,
        );
        final sign = app.reception.calls.firstWhere((c) => c['op'] == 'sign');
        expect(sign['version'], 3);
        expect(sign['name'], 'Juan Gómez');
        expect(app.transport.puts.single.path, '/tmp/firma-1.png');
        expect(app.exporter.cleaned, [
          '/tmp/firma-1.png',
        ]); // el dato personal no queda en el equipo

        // Vuelve a la pestaña, ya en solo lectura con el acta firmada.
        expect(find.text('Acta firmada'), findsOneWidget);
        expect(find.text('Firmada por: Juan Gómez'), findsOneWidget);
        expect(
          find.textContaining('Huella del contenido: a1b2c3d4…'),
          findsOneWidget,
        );
        expect(find.text('Recepción: firmada'), findsOneWidget);
        expect(find.text('Guardar'), findsNothing);
      },
    );

    testWidgets(
      '412 al firmar: no se firmó, se recarga y se avisa en el editor',
      (tester) async {
        final app = await openSignature(tester);
        app.reception.nextSignError = recError(412, 'PRECONDITION_FAILED');
        app.reception.live = {
          ...app.reception.live,
          'mileage': 2222,
          'version': 8,
        };
        await drawSignature(tester);
        await tester.tap(find.byType(Checkbox));
        await tester.pump();
        await tester.tap(find.text('Firmar y finalizar'));
        await tester.pumpAndSettle();
        expect(find.textContaining('no se firmó'), findsOneWidget);
        expect(
          find.text('Firmar y finalizar'),
          findsNothing,
        ); // volvió al editor
        expect(
          tester.widget<TextField>(field('Kilometraje (km)')).controller!.text,
          '2222',
        );
      },
    );

    testWidgets(
      'firma inválida: se queda en la pantalla con el trazo para corregir',
      (tester) async {
        final app = await openSignature(tester);
        app.reception.nextSignError = recError(422, 'SIGNATURE_INVALID');
        await drawSignature(tester);
        await tester.tap(find.byType(Checkbox));
        await tester.pump();
        await tester.tap(find.text('Firmar y finalizar'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('La firma no es válida o quedó en blanco'),
          findsOneWidget,
        );
        expect(find.text('Firmar y finalizar'), findsOneWidget);
        expect(find.text('Firmá acá'), findsNothing); // el trazo sigue ahí
        expect(
          app.exporter.cleaned,
          isNotEmpty,
        ); // y el temporal se limpió igual
      },
    );

    testWidgets(
      'no se puede cerrar ni editar mientras se firma; Deshacer y Limpiar funcionan',
      (tester) async {
        await openSignature(tester);
        await drawSignature(tester);
        expect(find.text('Firmá acá'), findsNothing);
        await tester.tap(find.text('Limpiar'));
        await tester.pump();
        expect(find.text('Firmá acá'), findsOneWidget);
        await drawSignature(tester);
        await tester.tap(find.text('Deshacer trazo'));
        await tester.pump();
        expect(find.text('Firmá acá'), findsOneWidget);
      },
    );
  });

  group('solo lectura y permisos', () {
    testWidgets(
      'mecánico (sin reception.write): ve la recepción, no puede editar ni firmar',
      (tester) async {
        await openReception(
          tester,
          permissions: technicianPermissions,
          role: 'TECHNICIAN',
          reception: receptionJson(
            version: 2,
            mileage: 123456,
            fuel: 6,
            belongings: 'Silla de bebé',
            checklist: [
              {'key': 'luces', 'state': 'ATTENTION', 'note': 'Falta una'},
            ],
            damages: [
              {'zone': 'FRONT', 'type': 'SCRATCH', 'note': 'Paragolpes'},
            ],
          ),
        );
        expect(
          find.textContaining(
            'Tu rol puede ver la recepción pero no modificarla',
          ),
          findsOneWidget,
        );
        expect(find.text('Kilometraje: 123.456 km'), findsOneWidget);
        expect(find.text('6 de 8'), findsOneWidget);
        expect(find.text('Atención'), findsOneWidget);
        expect(find.text('Sin registrar'), findsWidgets);
        expect(find.text('Frente: Rayón'), findsOneWidget);
        expect(find.text('Silla de bebé'), findsOneWidget);
        expect(find.text('Guardar'), findsNothing);
        expect(find.text('Firma del cliente'), findsNothing);
      },
    );

    testWidgets('mecánico y sin recepción: aviso, sin botón de registrar', (
      tester,
    ) async {
      await openReception(
        tester,
        permissions: technicianPermissions,
        role: 'TECHNICIAN',
      );
      expect(
        find.text('Todavía no se registró la recepción de este vehículo.'),
        findsOneWidget,
      );
      expect(find.text('Registrar recepción'), findsNothing);
    });

    testWidgets('sin reception.read no hay pestaña Recepción', (tester) async {
      await openReception(
        tester,
        permissions: ['work_orders.read', 'evidence.read'],
        role: 'TECHNICIAN',
      );
      expect(find.widgetWithText(Tab, 'Recepción'), findsNothing);
      expect(find.textContaining('Recepción: '), findsNothing);
    });

    testWidgets('orden cerrada: la recepción ya no se puede modificar', (
      tester,
    ) async {
      await openReception(
        tester,
        status: 'DELIVERED',
        reception: receptionJson(version: 2),
      );
      expect(
        find.text(
          'La orden está cerrada: la recepción ya no se puede modificar.',
        ),
        findsOneWidget,
      );
      expect(find.text('Guardar'), findsNothing);
    });

    testWidgets('orden cerrada sin recepción: lo dice', (tester) async {
      await openReception(tester, status: 'CANCELLED');
      expect(
        find.text('La orden se cerró sin que se registrara la recepción.'),
        findsOneWidget,
      );
    });
  });

  testWidgets(
    '"Fotos de ingreso" deja elegida la etapa Recepción y lleva a la pestaña Fotos',
    (tester) async {
      await openReception(
        tester,
        reception: receptionJson(version: 2),
        status: 'IN_REPAIR',
      );
      await tester.tap(find.textContaining('Fotos de ingreso').last);
      await tester.pumpAndSettle();
      final chip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Recepción'),
      );
      expect(chip.selected, isTrue); // aunque el estado sugeriría "Reparación"
      expect(find.text('Tomar foto'), findsOneWidget);
    },
  );
}
