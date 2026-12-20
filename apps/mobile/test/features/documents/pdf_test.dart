import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/documents/domain/usecases/pdf_service.dart';

import '../../support/auth_fixtures.dart';
import '../../support/documents_portal_fakes.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';

import 'package:gestiontm_mobile/features/documents/domain/entities/order_document.dart';

void main() {
  group('PdfService', () {
    late FakeDocumentsRepository repo;
    late FakeFileLauncher launcher;
    late PdfService service;

    setUp(() {
      repo = FakeDocumentsRepository();
      launcher = FakeFileLauncher();
      service = PdfService(repository: repo, launcher: launcher);
    });

    test('nombres de archivo como el panel web', () {
      expect(PdfService.fileName(123, OrderDocument.order), 'OT-000123.pdf');
      expect(
        PdfService.fileName(123, OrderDocument.reception),
        'OT-000123-ingreso.pdf',
      );
    });

    test('ver: descarga, guarda con ese nombre y abre', () async {
      await service.view('o1', 7, OrderDocument.reception);
      expect(repo.calls.single, ('o1', OrderDocument.reception));
      expect(launcher.saved.single, 'OT-000007-ingreso.pdf');
      expect(launcher.opened.single, '/tmp/pdf/OT-000007-ingreso.pdf');
    });

    test(
      'compartir: guarda y abre la hoja de compartir con un asunto claro',
      () async {
        await service.share('o1', 7, OrderDocument.order);
        expect(launcher.sharedFiles.single.path, '/tmp/pdf/OT-000007.pdf');
        expect(launcher.sharedFiles.single.subject, 'Orden OT-000007');
        expect(launcher.opened, isEmpty);
      },
    );

    test('un PDF vacío es un error y no se abre', () async {
      repo.bytes = Uint8List(0);
      await expectLater(
        service.view('o1', 7, OrderDocument.order),
        throwsA(isA<StateError>()),
      );
      expect(launcher.opened, isEmpty);
      expect(launcher.saved, isEmpty);
    });
  });

  group('menú PDF de la orden', () {
    Future<TestApp> openOrder(
      WidgetTester tester, {
      List<String> permissions = technicianPermissions,
    }) async {
      final app = TestApp(
        api: FakeAuthRepository()..onRefresh = (_) async => grant(),
        store: InMemoryRefreshTokenStore('rt'),
        repo: FakeOrdersRepository(
          [order(2, status: WorkOrderStatus.inRepair)],
          detail: {
            ...orderDetailJson(number: 2),
            'allowedTransitions': <String>[],
          },
        ),
        permissions: permissions,
      );
      await app.pump(tester);
      await tester.tap(find.text('OT-000002'));
      await tester.pumpAndSettle();
      return app;
    }

    testWidgets('ver la orden: descarga y abre el PDF', (tester) async {
      final app = await openOrder(tester);
      await tester.tap(find.byTooltip('PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver orden'));
      await tester.pumpAndSettle();
      expect(app.documents.calls.single.$2, OrderDocument.order);
      expect(app.launcher.opened.single, '/tmp/pdf/OT-000002.pdf');
    });

    testWidgets('compartir el acta de recepción', (tester) async {
      final app = await openOrder(tester);
      await tester.tap(find.byTooltip('PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Compartir acta de recepción'));
      await tester.pumpAndSettle();
      expect(app.documents.calls.single.$2, OrderDocument.reception);
      expect(
        app.launcher.sharedFiles.single.subject,
        'Acta de recepción OT-000002',
      );
    });

    testWidgets(
      'error de red: mensaje claro y el menú vuelve a estar disponible',
      (tester) async {
        final app = await openOrder(tester);
        app.documents.error = const ApiException.network();
        await tester.tap(find.byTooltip('PDF'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ver orden'));
        await tester.pumpAndSettle();
        expect(find.textContaining('No pudimos conectarnos'), findsOneWidget);
        expect(app.launcher.opened, isEmpty);
        app.documents.error = null;
        await tester.tap(find.byTooltip('PDF'));
        await tester.pumpAndSettle();
        expect(find.text('Ver orden'), findsOneWidget);
      },
    );

    testWidgets('sin visor de PDF instalado: mensaje útil', (tester) async {
      final app = await openOrder(tester);
      app.launcher.openError = StateError('no app');
      await tester.tap(find.byTooltip('PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver orden'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No pudimos abrir el PDF'), findsOneWidget);
    });

    testWidgets('sin documents.read no hay menú de PDF', (tester) async {
      await openOrder(tester, permissions: ['work_orders.read']);
      expect(find.byTooltip('PDF'), findsNothing);
    });
  });
}
