import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';

import 'fixtures.dart';

void main() {
  final fx = loadFixture('work_order_transitions.json') as Map<String, dynamic>;

  test('los 8 estados coinciden con el contrato', () {
    expect(
      WorkOrderStatus.values.map((s) => s.wire).toList(),
      (fx['statuses'] as List).cast<String>(),
    );
  });

  test('tabla de transiciones coincide con el contrato', () {
    final expected = (fx['transitions'] as Map<String, dynamic>);
    for (final s in WorkOrderStatus.values) {
      expect(
        s.allowedTransitions.map((t) => t.wire).toList(),
        (expected[s.wire] as List).cast<String>(),
        reason: s.wire,
      );
    }
  });

  test('evaluateTransition coincide en todas las combinaciones', () {
    final cases = (fx['evaluate'] as List).cast<Map<String, dynamic>>();
    expect(cases, hasLength(8 * 8 * 4));
    for (final c in cases) {
      final from = WorkOrderStatus.tryParse(c['from'] as String)!;
      final to = WorkOrderStatus.tryParse(c['to'] as String)!;
      final d = evaluateTransition(
        from,
        to,
        approvalOverride: c['approvalOverride'] as bool,
        estimateApproved: c['estimateApproved'] as bool,
      );
      final r = c['result'] as Map<String, dynamic>;
      final reason = '$c';
      if (r['ok'] == true) {
        expect(d, isA<TransitionAllowed>(), reason: reason);
        d as TransitionAllowed;
        expect(
          d.approvalOverrideUsed,
          r['approvalOverrideUsed'],
          reason: reason,
        );
        expect(d.approvedByEstimate, r['approvedByEstimate'], reason: reason);
      } else {
        expect(d, isA<TransitionRejected>(), reason: reason);
        d as TransitionRejected;
        expect(_reasonWire(d.reason), r['reason'], reason: reason);
        expect(
          d.allowed.map((s) => s.wire).toList(),
          (r['allowed'] as List).cast<String>(),
        );
      }
    }
  });

  test('etiquetas públicas coinciden con el contrato', () {
    for (final c in (fx['publicLabels'] as List).cast<Map<String, dynamic>>()) {
      final s = WorkOrderStatus.tryParse(c['status'] as String)!;
      expect(
        s.publicLabel(showWaitingParts: c['showWaitingParts'] as bool),
        c['label'],
      );
    }
  });

  test('siguiente sugerido siempre es una transición permitida', () {
    for (final s in WorkOrderStatus.values) {
      final next = s.suggestedNext;
      if (next != null) {
        expect(s.allowedTransitions, contains(next), reason: s.wire);
      }
    }
  });

  test('tryParse devuelve null para valores desconocidos', () {
    expect(WorkOrderStatus.tryParse('NOPE'), isNull);
    expect(WorkOrderStatus.tryParse(null), isNull);
  });
}

String _reasonWire(TransitionRejection r) => switch (r) {
  TransitionRejection.terminalStatus => 'TERMINAL_STATUS',
  TransitionRejection.sameStatus => 'SAME_STATUS',
  TransitionRejection.notAllowed => 'NOT_ALLOWED',
  TransitionRejection.approvalRequired => 'APPROVAL_REQUIRED',
};
