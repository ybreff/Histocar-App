import '../../../auth/domain/entities/auth_entities.dart';

class Member {
  const Member({
    required this.membershipId,
    required this.fullName,
    required this.role,
  });

  /// Id de la membresía: es lo que pide `PUT /assignee`.
  final String membershipId;
  final String fullName;
  final MembershipRole? role;
}
