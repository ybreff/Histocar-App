import '../../domain/entities/part.dart';

Part partFromJson(Map<String, dynamic> j) => Part(
  id: j['id'] as String,
  code: j['code'] as String,
  name: j['name'] as String,
  unit: j['unit'] as String,
  onHand: j['onHand'] as num,
  active: j['active'] as bool? ?? true,
  salePrice: j['salePrice'] as num?,
  taxRate: j['taxRate'] as num?,
);
