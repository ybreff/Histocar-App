import '../../../../domain/money.dart';
import '../../domain/entities/estimate_entities.dart';
import '../../../../domain/item_kind.dart';

EstimateSummary estimateSummaryFromJson(Map<String, dynamic> j) =>
    EstimateSummary(
      id: j['id'] as String,
      number: j['number'] as int,
      version: j['version'] as int,
      status: EstimateStatus.parse(j['status'] as String?),
      currency: Currency.parse(j['currency'] as String?),
      total: centsOf(j['total'] as num),
      validUntil: j['validUntil'] as String?,
      sentAt: j['sentAt'] as String?,
      rowVersion: j['rowVersion'] as int,
    );

EstimateItem estimateItemFromJson(Map<String, dynamic> j) => EstimateItem(
  id: j['id'] as String,
  kind: ItemKind.parse(j['kind'] as String?),
  description: j['description'] as String,
  quantity: j['quantity'] as num,
  unitPrice: j['unitPrice'] as num,
  discountPct: j['discountPct'] as num? ?? 0,
  taxRate: j['taxRate'] as num? ?? 0.22,
  lineTotal: centsOf(j['lineTotal'] as num? ?? 0),
  optional: j['optional'] as bool? ?? false,
);

EstimateDecision estimateDecisionFromJson(Map<String, dynamic> j) =>
    EstimateDecision(
      approved: j['decision'] == 'APPROVED',
      channel: DecisionChannel.parse(j['channel'] as String?),
      decidedByName: j['decidedByName'] as String? ?? '',
      reason: j['reason'] as String?,
      acceptedTotal: centsOf(j['acceptedTotal'] as num? ?? 0),
      acceptedCurrency: Currency.parse(j['acceptedCurrency'] as String?),
      decidedAt: j['decidedAt'] as String,
    );

Estimate estimateFromJson(Map<String, dynamic> j) {
  final s = estimateSummaryFromJson(j);
  return Estimate(
    id: s.id,
    number: s.number,
    version: s.version,
    status: s.status,
    currency: s.currency,
    total: s.total,
    validUntil: s.validUntil,
    sentAt: s.sentAt,
    rowVersion: s.rowVersion,
    subtotal: centsOf(j['subtotal'] as num? ?? 0),
    taxTotal: centsOf(j['taxTotal'] as num? ?? 0),
    notes: j['notes'] as String?,
    contentHash: j['contentHash'] as String?,
    items: [
      for (final i in (j['items'] as List? ?? const []))
        estimateItemFromJson(i as Map<String, dynamic>),
    ],
    decision: j['decision'] == null
        ? null
        : estimateDecisionFromJson(j['decision'] as Map<String, dynamic>),
  );
}

SendResult sendResultFromJson(Map<String, dynamic> j) {
  final change = j['orderStatusChange'] as Map<String, dynamic>? ?? const {};
  return SendResult(
    estimate: estimateFromJson(j['estimate'] as Map<String, dynamic>),
    orderStatusChanged: change['changed'] as bool? ?? false,
    orderNotMovedMessage: change['message'] as String?,
  );
}

DecideResult decideResultFromJson(Map<String, dynamic> j) => DecideResult(
  estimate: estimateFromJson(j['estimate'] as Map<String, dynamic>),
  copiedItems: j['copiedItems'] as int? ?? 0,
);
