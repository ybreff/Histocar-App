import 'package:gestiontm_mobile/features/inventory/domain/entities/part.dart';
import 'package:gestiontm_mobile/features/inventory/domain/repositories/parts_repository.dart';

Part testPart({
  String id = 'p1',
  String code = 'ACE-5W30',
  String name = 'Aceite 5W30',
  String unit = 'lt',
  num onHand = 10,
  num? salePrice = 450.5,
  num? taxRate = 0.22,
}) => Part(
  id: id,
  code: code,
  name: name,
  unit: unit,
  onHand: onHand,
  active: true,
  salePrice: salePrice,
  taxRate: taxRate,
);

class FakePartsRepository implements PartsRepository {
  FakePartsRepository([List<Part>? parts]) : parts = parts ?? [testPart()];

  final List<Part> parts;
  final searches = <String>[];

  @override
  Future<List<Part>> search(String q, {int limit = 8}) async {
    searches.add(q);
    final text = q.toLowerCase();
    return [
      for (final p in parts)
        if (text.isEmpty ||
            p.name.toLowerCase().contains(text) ||
            p.code.toLowerCase().contains(text))
          p,
    ];
  }

  @override
  Future<Part?> get(String id) async {
    for (final p in parts) {
      if (p.id == id) return p;
    }
    return null;
  }
}
