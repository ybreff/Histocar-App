import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/evidence/data/mappers/evidence_mappers.dart';
import 'package:gestiontm_mobile/features/evidence/domain/entities/evidence_entities.dart';
import 'package:gestiontm_mobile/features/evidence/domain/logic/evidence_rules.dart';

import '../../support/upload_fakes.dart';

void main() {
  final now = DateTime.now();
  EvidenceItem item({String stage = 'REPAIR', String by = 'u1'}) =>
      evidenceItemFromJson(evidenceJson('e1', stage: stage, by: by));

  bool can({
    required EvidenceItem it,
    Set<String> permissions = const {'evidence.delete'},
    WorkOrderStatus? status,
    bool signed = false,
  }) => canDeleteEvidence(
    permissions: permissions,
    userId: 'u1',
    item: it,
    now: now,
    orderStatus: status,
    receptionSigned: signed,
  );

  test('orden cerrada: nadie borra, ni con delete_any', () {
    for (final s in [WorkOrderStatus.delivered, WorkOrderStatus.cancelled]) {
      expect(can(it: item(), status: s), isFalse);
      expect(
        can(
          it: item(by: 'otro'),
          status: s,
          permissions: {'evidence.delete_any'},
        ),
        isFalse,
      );
    }
    expect(can(it: item(), status: WorkOrderStatus.inRepair), isTrue);
  });

  test('recepción firmada sella solo las fotos de Ingreso', () {
    expect(can(it: item(stage: 'RECEPTION'), signed: true), isFalse);
    expect(
      can(
        it: item(stage: 'RECEPTION', by: 'otro'),
        signed: true,
        permissions: {'evidence.delete_any'},
      ),
      isFalse,
    );
    expect(can(it: item(stage: 'RECEPTION'), signed: false), isTrue);
    expect(can(it: item(stage: 'DIAGNOSIS'), signed: true), isTrue);
  });

  test('etapa bloqueada y captura efectiva', () {
    expect(
      isStageLocked(EvidenceStage.reception, receptionSigned: true),
      isTrue,
    );
    expect(isStageLocked(EvidenceStage.repair, receptionSigned: true), isFalse);
    expect(
      isStageLocked(EvidenceStage.reception, receptionSigned: false),
      isFalse,
    );
  });
}
