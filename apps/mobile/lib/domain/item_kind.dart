enum ItemKind {
  labor('LABOR', 'Mano de obra'),
  part('PART', 'Repuesto'),
  other('OTHER', 'Otro');

  const ItemKind(this.wire, this.label);

  final String wire;
  final String label;

  static ItemKind parse(String? wire) =>
      values.firstWhere((k) => k.wire == wire, orElse: () => other);
}
