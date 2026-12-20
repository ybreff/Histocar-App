import '../../domain/entities/customer_entities.dart';

Customer customerFromJson(Map<String, dynamic> j) => Customer(
  id: j['id'] as String,
  fullName: j['fullName'] as String,
  phone: j['phone'] as String?,
  kind: j['kind'] as String? ?? 'PERSON',
  documentId: j['documentId'] as String?,
  email: j['email'] as String?,
);
