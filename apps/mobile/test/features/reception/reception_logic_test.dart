import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/features/evidence/domain/repositories/upload_ports.dart';
import 'package:gestiontm_mobile/features/reception/domain/entities/reception_draft.dart';
import 'package:gestiontm_mobile/features/reception/domain/entities/reception_model.dart';
import 'package:gestiontm_mobile/features/reception/domain/logic/signature_model.dart';
import 'package:gestiontm_mobile/features/reception/domain/usecases/reception_signer.dart';

import '../../support/reception_fakes.dart';
import '../../support/upload_fakes.dart';

import 'package:gestiontm_mobile/features/reception/data/mappers/reception_mappers.dart';

void main() {
  group('modelo', () {
    test('parsea la recepción y descarta ítems desconocidos sin romper', () {
      final r = receptionFromJson(
        receptionJson(
          checklist: [
            {'key': 'luces', 'state': 'ATTENTION', 'note': 'Falta una'},
            {'key': 'item_futuro', 'state': 'OK'},
            {'key': 'radio', 'state': 'ESTADO_FUTURO'},
          ],
          damages: [
            {'zone': 'FRONT', 'type': 'SCRATCH', 'note': 'Paragolpes'},
            {'zone': 'ZONA_NUEVA', 'type': 'DENT'},
          ],
          signed: true,
        ),
      );
      expect(r.checklist.keys, [ChecklistKey.luces]);
      expect(r.checklist[ChecklistKey.luces]!.note, 'Falta una');
      expect(r.damages, hasLength(1));
      expect(r.signed, isTrue);
      expect(r.shortHash, startsWith('a1b2c3d4…'));
      expect(r.shortHash!.length, 8 + 1 + 8);
    });

    test('sin recepción: exists=false y todo vacío', () {
      final r = receptionFromJson(receptionJson(exists: false));
      expect(r.exists, isFalse);
      expect(r.version, 0);
      expect(r.checklist, isEmpty);
    });

    test('15 ítems estándar en el orden del contrato', () {
      expect(ChecklistKey.values.map((k) => k.wire), [
        'luces',
        'espejos',
        'parabrisas',
        'limpiaparabrisas',
        'neumaticos',
        'tazas_llantas',
        'rueda_auxiliar',
        'gato_y_llave',
        'radio',
        'aire_acondicionado',
        'tablero_testigos',
        'tapizado',
        'alfombras',
        'documentacion',
        'otros',
      ]);
    });
  });

  group('borrador', () {
    test('toRequest: orden estándar, notas recortadas, vacías omitidas, reemplazo total', () {
      var d = const ReceptionDraft(
        mileage: ' 120000 ',
        fuel: 6,
        belongings: '  cargador  ',
      );
      d = d
          .withState(ChecklistKey.radio, ChecklistState.missing)
          .withState(ChecklistKey.luces, ChecklistState.attention)
          .withNote(ChecklistKey.luces, '  falta una  ')
          .withState(ChecklistKey.espejos, ChecklistState.ok)
          .withNote(ChecklistKey.espejos, '   ');
      d = d.copyWith(
        damages: [
          const Damage(
            zone: DamageZone.front,
            type: DamageType.scratch,
            note: ' rayón ',
          ),
          const Damage(
            zone: DamageZone.wheels,
            type: DamageType.dent,
            note: '',
          ),
        ],
      );
      final r = d.toRequest();
      expect(r['mileage'], 120000);
      expect(r['fuelLevel'], 6);
      expect(r['belongings'], 'cargador');
      expect(r['checklist'], [
        {'key': 'luces', 'state': 'ATTENTION', 'note': 'falta una'},
        {'key': 'espejos', 'state': 'OK'},
        {'key': 'radio', 'state': 'MISSING'},
      ]);
      expect(r['damages'], [
        {'zone': 'FRONT', 'type': 'SCRATCH', 'note': 'rayón'},
        {'zone': 'WHEELS', 'type': 'DENT'},
      ]);
    });

    test('lo vacío se envía como null (la API reemplaza todo)', () {
      final r = const ReceptionDraft().toRequest();
      expect(r['mileage'], isNull);
      expect(r['fuelLevel'], isNull);
      expect(r['belongings'], isNull);
      expect(r['checklist'], isEmpty);
      expect(r['damages'], isEmpty);
    });

    test('"Marcar lo pendiente como Bien" no pisa lo ya revisado', () {
      final d = const ReceptionDraft()
          .withState(ChecklistKey.luces, ChecklistState.missing)
          .markPendingOk();
      expect(d.reviewedCount, 15);
      expect(d.checklist[ChecklistKey.luces]!.state, ChecklistState.missing);
      expect(d.checklist[ChecklistKey.radio]!.state, ChecklistState.ok);
    });

    test('withState(null) deja el ítem sin registrar; la nota solo existe con estado', () {
      var d = const ReceptionDraft().withNote(ChecklistKey.luces, 'x');
      expect(d.checklist, isEmpty);
      d = d
          .withState(ChecklistKey.luces, ChecklistState.ok)
          .withNote(ChecklistKey.luces, 'n');
      d = d.withState(ChecklistKey.luces, ChecklistState.attention);
      expect(
        d.checklist[ChecklistKey.luces]!.note,
        'n',
      ); // conserva la nota al cambiar de estado
      expect(d.withState(ChecklistKey.luces, null).checklist, isEmpty);
    });

    test('validación: km, límites de texto, notas y cantidad de daños', () {
      expect(const ReceptionDraft(mileage: '12a').validate().keys, ['mileage']);
      expect(const ReceptionDraft(mileage: '10000000').validate().keys, [
        'mileage',
      ]);
      expect(const ReceptionDraft(mileage: '9999999').validate(), isEmpty);
      expect(ReceptionDraft(belongings: 'a' * 1001).validate().keys, [
        'belongings',
      ]);
      expect(ReceptionDraft(belongings: 'a' * 1000).validate(), isEmpty);
      final longNote = const ReceptionDraft()
          .withState(ChecklistKey.luces, ChecklistState.ok)
          .withNote(ChecklistKey.luces, 'a' * 201);
      expect(longNote.validate().keys, ['note:luces']);
      final many = ReceptionDraft(
        damages: List.filled(
          51,
          const Damage(zone: DamageZone.roof, type: DamageType.other),
        ),
      );
      expect(many.validate().keys, ['damages']);
    });

    test(
      'sameContentAs ignora espacios y notas vacías; detecta cambios reales',
      () {
        final a = const ReceptionDraft(
          mileage: '10',
          belongings: 'x',
        ).withState(ChecklistKey.luces, ChecklistState.ok);
        final b = const ReceptionDraft(mileage: ' 10 ', belongings: ' x ')
            .withState(ChecklistKey.luces, ChecklistState.ok)
            .withNote(ChecklistKey.luces, '  ');
        expect(a.sameContentAs(b), isTrue);
        expect(
          a.sameContentAs(
            b.withState(ChecklistKey.luces, ChecklistState.missing),
          ),
          isFalse,
        );
      },
    );

    test('ida y vuelta por JSON (persistencia local)', () {
      final d = const ReceptionDraft(mileage: '5', fuel: 3, belongings: 'b')
          .withState(ChecklistKey.radio, ChecklistState.attention)
          .withNote(ChecklistKey.radio, 'n')
          .copyWith(
            damages: [
              const Damage(
                zone: DamageZone.left,
                type: DamageType.broken,
                note: 'x',
              ),
            ],
          );
      final back = receptionDraftFromJson(receptionDraftToJson(d));
      expect(back.sameContentAs(d), isTrue);
      expect(back.checklist[ChecklistKey.radio]!.note, 'n');
    });

    test('fromReception y a la inversa conservan el contenido', () {
      final r = receptionFromJson(
        receptionJson(
          mileage: 9,
          fuel: 8,
          belongings: 'cosas',
          checklist: [
            {'key': 'otros', 'state': 'NA'},
          ],
        ),
      );
      final d = ReceptionDraft.fromReception(r);
      expect(d.mileage, '9');
      expect(d.fuel, 8);
      expect(
        d.checklist[ChecklistKey.otros]!.state,
        ChecklistState.notApplicable,
      );
      expect(d.belongings, 'cosas');
    });
  });

  group('fusión con una versión nueva del servidor (keepDirtyValues)', () {
    ReceptionDraft base() => const ReceptionDraft(
      mileage: '100',
      fuel: 2,
      belongings: 'a',
    ).withState(ChecklistKey.luces, ChecklistState.ok);

    test(
      'lo que el usuario no tocó toma lo nuevo; lo que tocó se conserva',
      () {
        final mine = base().copyWith(belongings: 'mi texto');
        final server = base().copyWith(mileage: '150', fuel: () => 7);
        final m = mergeDraft(
          oldBaseline: base(),
          draft: mine,
          newServer: server,
        );
        expect(m.belongings, 'mi texto'); // tocado por el usuario
        expect(m.mileage, '150'); // sin tocar: lo nuevo
        expect(m.fuel, 7);
      },
    );

    test('checklist ítem por ítem', () {
      final mine = base().withState(ChecklistKey.radio, ChecklistState.missing);
      final server = base()
          .withState(
            ChecklistKey.luces,
            ChecklistState.attention,
          ) // otra persona cambió luces
          .withState(ChecklistKey.radio, ChecklistState.ok); // y también radio
      final m = mergeDraft(oldBaseline: base(), draft: mine, newServer: server);
      expect(
        m.checklist[ChecklistKey.luces]!.state,
        ChecklistState.attention,
      ); // lo nuevo
      expect(
        m.checklist[ChecklistKey.radio]!.state,
        ChecklistState.missing,
      ); // lo mío
    });

    test('daños: si no los toqué, toma los del servidor; si sí, los míos', () {
      const d1 = Damage(zone: DamageZone.front, type: DamageType.dent);
      const d2 = Damage(zone: DamageZone.rear, type: DamageType.scratch);
      final server = base().copyWith(damages: [d1]);
      expect(
        mergeDraft(
          oldBaseline: base(),
          draft: base(),
          newServer: server,
        ).damages,
        [d1],
      );
      final mine = base().copyWith(damages: [d2]);
      expect(
        mergeDraft(oldBaseline: base(), draft: mine, newServer: server).damages,
        [d2],
      );
    });

    test('un ítem quitado por el servidor desaparece si yo no lo toqué', () {
      final server = const ReceptionDraft(
        mileage: '100',
        fuel: 2,
        belongings: 'a',
      );
      final m = mergeDraft(
        oldBaseline: base(),
        draft: base(),
        newServer: server,
      );
      expect(m.checklist, isEmpty);
    });
  });

  group('firma: validez del trazo', () {
    Strokes line(int points, double length) => [
      [
        for (var i = 0; i < points; i++)
          Offset(0.1 + length * i / (points - 1), 0.5),
      ],
    ];

    test(
      'sin trazos: en blanco',
      () => expect(checkSignature([]), SignatureCheck.blank),
    );

    test('un toque o muy pocos puntos: demasiado corta', () {
      expect(
        checkSignature([
          [const Offset(0.5, 0.5)],
        ]),
        SignatureCheck.tooShort,
      );
      expect(checkSignature(line(5, 0.8)), SignatureCheck.tooShort);
    });

    test('recorrido < 15 % del ancho: demasiado corta; ≥ 15 %: válida', () {
      expect(checkSignature(line(20, 0.10)), SignatureCheck.tooShort);
      expect(checkSignature(line(20, 0.16)), SignatureCheck.ok);
    });

    test(
      'el largo se mide en anchos (el eje y pesa según la relación de aspecto)',
      () {
        final vertical = [
          [for (var i = 0; i < 10; i++) Offset(0.5, i / 9)],
        ];
        // 1.0 de alto normalizado = 1/aspect anchos = 0.375
        expect(
          signaturePathLength(vertical),
          closeTo(1 / signatureAspect, 1e-9),
        );
      },
    );
  });

  group('firma: exportación', () {
    test('reduce un 25 % por intento hasta entrar en 300 KB', () async {
      final widths = <int>[];
      final bytes = await shrinkUntilFits((w) async {
        widths.add(w);
        return Uint8List(w > 500 ? 400 * 1024 : 100 * 1024);
      });
      expect(widths, [800, 600, 450]);
      expect(bytes.length, 100 * 1024);
    });

    test('si ni así entra (lado < 32 px), falla con mensaje', () async {
      await expectLater(
        shrinkUntilFits((w) async => Uint8List(400 * 1024)),
        throwsA(isA<SignatureExportException>()),
      );
    });

    testWidgets(
      'renderiza un PNG real opaco de 800×300 que entra en el límite',
      (tester) async {
        final strokes = [
          [
            for (var i = 0; i < 30; i++)
              Offset(0.1 + 0.8 * i / 29, 0.5 + 0.2 * (i.isEven ? 1 : -1)),
          ],
        ];
        final bytes = await tester.runAsync(
          () => shrinkUntilFits((w) => renderSignaturePng(strokes, w)),
        );
        expect(bytes!.sublist(0, 8), [
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
        ]);
        expect(bytes.length, lessThanOrEqualTo(signatureMaxBytes));
        final codec = await tester.runAsync(() => instantiateImageCodec(bytes));
        final frame = await tester.runAsync(() => codec!.getNextFrame());
        expect(frame!.image.width, 800);
        expect(frame.image.height, 300);
      },
    );
  });

  group('firmar en 3 pasos', () {
    late FakeReceptionRepository api;
    late FakeTransport transport;
    late ReceptionSigner signer;
    final steps = <SignStep>[];

    setUp(() {
      api = FakeReceptionRepository(receptionJson(version: 3));
      transport = FakeTransport((_, _, _) async {});
      signer = ReceptionSigner(api: api, transport: transport);
      steps.clear();
    });

    Future<dynamic> run({String name = '  Juan Gómez '}) => signer.sign(
      orderId: 'order-2',
      version: 3,
      signedByName: name,
      pngPath: '/tmp/firma.png',
      pngSizeBytes: 12345,
      onStep: steps.add,
    );

    test(
      'camino feliz: URL → PUT con headers exactos → sign con la versión vista',
      () async {
        final r = await run();
        expect(steps, [
          SignStep.preparing,
          SignStep.uploading,
          SignStep.signing,
        ]);
        expect(api.calls.map((c) => c['op']), ['ticket', 'sign']);
        expect(api.calls.first['size'], 12345);
        expect(api.calls.first['key'], 'sig-order-2-v3-a1');
        expect(transport.puts.single.headers, {
          'Content-Type': 'image/png',
          'x-goog-content-length-range': '12345,12345',
        });
        expect(transport.puts.single.path, '/tmp/firma.png');
        expect(api.calls.last['version'], 3);
        expect(api.calls.last['name'], '  Juan Gómez '); // la API recorta
        expect((r as Reception).signed, isTrue);
      },
    );

    test('403 del almacenamiento: pide una URL nueva (clave nueva) y reintenta una vez', () async {
      transport.handler = (call, _, _) async {
        if (call == 1) {
          throw const UploadTransportException(TransportFailure.expired, 403);
        }
      };
      final r = await run();
      expect(api.calls.where((c) => c['op'] == 'ticket').map((c) => c['key']), [
        'sig-order-2-v3-a1',
        'sig-order-2-v3-a2',
      ]);
      expect((r as Reception).signed, isTrue);
    });

    test('dos 403 seguidos: falla (no entra en bucle)', () async {
      transport.handler = (_, _, _) async =>
          throw const UploadTransportException(TransportFailure.expired, 403);
      await expectLater(run(), throwsA(isA<SignException>()));
      expect(api.calls.where((c) => c['op'] == 'ticket'), hasLength(2));
    });

    test('sin red al subir: error de conexión y no firma', () async {
      transport.handler = (_, _, _) async =>
          throw const UploadTransportException(TransportFailure.network);
      await expectLater(
        run(),
        throwsA(
          isA<SignException>().having(
            (e) => e.failure,
            'failure',
            SignFailure.network,
          ),
        ),
      );
      expect(api.calls.any((c) => c['op'] == 'sign'), isFalse);
    });

    test('412 al firmar: la recepción cambió; hay que recargar', () async {
      api.nextSignError = recError(412, 'PRECONDITION_FAILED');
      await expectLater(
        run(),
        throwsA(
          isA<SignException>()
              .having((e) => e.failure, 'failure', SignFailure.stale)
              .having((e) => e.needsReload, 'needsReload', isTrue)
              .having((e) => e.message, 'message', contains('no se firmó')),
        ),
      );
    });

    test('clasificación de errores del servidor', () {
      SignFailure f(int s, String c) =>
          classifySignError(ApiException(status: s, code: c)).failure;
      expect(f(409, 'RECEPTION_ALREADY_SIGNED'), SignFailure.alreadySigned);
      expect(f(409, 'WORK_ORDER_CLOSED'), SignFailure.closed);
      expect(f(409, 'SIGNATURE_NOT_UPLOADED'), SignFailure.badImage);
      expect(f(422, 'SIGNATURE_MIME_MISMATCH'), SignFailure.badImage);
      expect(f(422, 'SIGNATURE_TOO_LARGE'), SignFailure.badImage);
      expect(f(422, 'SIGNATURE_INVALID'), SignFailure.badImage);
      expect(f(500, 'X'), SignFailure.other);
      expect(
        classifySignError(const ApiException.network()).failure,
        SignFailure.network,
      );
      expect(
        classifySignError(ApiException(status: 422, code: 'SIGNATURE_INVALID'))
            .needsReload,
        isFalse,
      );
    });
  });
}
