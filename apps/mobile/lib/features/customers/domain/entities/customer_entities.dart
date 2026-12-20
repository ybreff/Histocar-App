class Customer {
  const Customer({
    required this.id,
    required this.fullName,
    required this.phone,
    this.kind = 'PERSON',
    this.documentId,
    this.email,
  });

  final String id;
  final String fullName;

  /// E.164, p. ej. `+59899123456`.
  final String? phone;
  final String kind;
  final String? documentId;
  final String? email;
}
