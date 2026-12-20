import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/dashboard/presentation/providers/dashboard_controller.dart';
import 'package:gestiontm_mobile/features/orders/domain/entities/order_entities.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_fixtures.dart';
import '../../support/order_fixtures.dart';
import '../../support/pump_app.dart';

import 'package:gestiontm_mobile/domain/cursor_page.dart';

void main() {
  // 2026-12-05 15:00 UTC = 12:00 en Montevideo.
  final now = DateTime.utc(2026, 12, 5, 15);

  Map<WorkOrderStatus, CursorPage<OrderSummary>> pages(
    Map<WorkOrderStatus, List<OrderSummary>> m, {
    Set<WorkOrderStatus> more = const {},
  }) => {
    for (final e in m.entries)
      e.key: CursorPage(
        items: e.value,
        nextCursor: more.contains(e.key) ? 'c' : null,
      ),
  };

  group('buildDashboard', () {
    test('cuenta por estado y marca "100+" cuando hay más páginas', () {
      final d = buildDashboard(
        pages(
          {
            WorkOrderStatus.received: [order(1), order(2)],
            WorkOrderStatus.inRepair: [
              order(3, status: WorkOrderStatus.inRepair),
            ],
          },
          more: {WorkOrderStatus.inRepair},
        ),
        now,
      );
      expect(d.counts[WorkOrderStatus.received]!.label, '2');
      expect(d.counts[WorkOrderStatus.inRepair]!.label, '1+');
      expect(d.counts[WorkOrderStatus.diagnosing]!.label, '0');
      expect(d.totalOpen, 3);
    });

    test(
      'vencidas: antes de hoy (hora de Montevideo), la más atrasada primero',
      () {
        final d = buildDashboard(
          pages({
            WorkOrderStatus.inRepair: [
              orderPromised(1, '2026-12-04T21:00:00.000Z'), // ayer
              orderPromised(2, '2026-12-01T21:00:00.000Z'), // hace días
              orderPromised(3, '2026-12-06T21:00:00.000Z'), // mañana
            ],
          }),
          now,
        );
        expect(d.overdue.map((o) => o.number), [2, 1]);
        expect(d.dueToday, isEmpty);
      },
    );

    test('hoy se mide por día calendario de Montevideo, no de UTC', () {
      // 2026-12-06T01:00Z = 05/12 22:00 en Montevideo: sigue siendo "hoy".
      // 2026-12-05T02:00Z = 04/12 23:00 en Montevideo: es ayer.
      final d = buildDashboard(
        pages({
          WorkOrderStatus.inRepair: [
            orderPromised(1, '2026-12-06T01:00:00.000Z'),
            orderPromised(2, '2026-12-05T02:00:00.000Z'),
            orderPromised(3, '2026-12-05T20:00:00.000Z'),
          ],
        }),
        now,
      );
      expect(d.dueToday.map((o) => o.number), [3, 1]); // ordenadas por hora
      expect(d.overdue.map((o) => o.number), [2]);
    });

    test('sin fecha prometida no cuenta como vencida ni de hoy; se muestran hasta 5', () {
      final d = buildDashboard(
        pages({
          WorkOrderStatus.received: [order(1)],
          WorkOrderStatus.inRepair: [
            for (var i = 10; i < 18; i++)
              orderPromised(i, '2026-11-0${i - 9}T21:00:00.000Z'),
          ],
        }),
        now,
      );
      expect(d.overdue, hasLength(5));
      expect(d.overdue.first.number, 10);
    });
  });

  group('pantalla Resumen', () {
    Future<TestApp> openSummary(
      WidgetTester tester,
      FakeOrdersRepository repo,
    ) async {
      final app = TestApp(
        api: FakeAuthRepository()..onRefresh = (_) async => grant(),
        store: InMemoryRefreshTokenStore('rt'),
        repo: repo,
      );
      await app.pump(tester);
      tester.view.physicalSize = const Size(
        1000,
        4000,
      ); // la lista perezosa construye todo
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resumen'));
      await tester.pumpAndSettle();
      return app;
    }

    testWidgets(
      'contadores, vencidas y de hoy; el técnico consulta solo lo suyo',
      (tester) async {
        final repo = FakeOrdersRepository([
          order(1),
          order(2, status: WorkOrderStatus.inRepair),
          orderPromised(3, '2020-01-01T21:00:00.000Z'),
          order(9, status: WorkOrderStatus.delivered), // cerrada: no cuenta
        ]);
        await openSummary(tester, repo);
        expect(find.text('Órdenes abiertas'), findsOneWidget);
        expect(find.text('Vencidas'), findsOneWidget);
        expect(find.text('Se entregan hoy'), findsOneWidget);
        expect(find.textContaining('OT-000003 · SBD1357'), findsOneWidget);
        // El técnico del fixture pide siempre assigned=me.
        expect(
          repo.calls
              .where((c) => c['limit'] == 100)
              .every((c) => c['assigned'] == 'me'),
          isTrue,
        );
        expect(
          repo.calls.where((c) => c['limit'] == 100),
          hasLength(6),
        ); // un estado abierto por consulta
      },
    );

    testWidgets('tocar un contador lleva a Órdenes filtrada por ese estado', (
      tester,
    ) async {
      final repo = FakeOrdersRepository([
        order(1),
        order(2, status: WorkOrderStatus.inRepair),
      ]);
      await openSummary(tester, repo);
      await tester.tap(find.text('En reparación').first);
      await tester.pumpAndSettle();
      expect(repo.calls.last['status'], WorkOrderStatus.inRepair);
      expect(find.text('OT-000002'), findsOneWidget);
      expect(find.text('OT-000001'), findsNothing);
    });
  });
}
