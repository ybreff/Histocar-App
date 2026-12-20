import '../entities/member.dart';

abstract interface class MembersRepository {
  /// Miembros activos del taller. Solo OWNER/ADMIN (`members.read`).
  Future<List<Member>> activeMembers();
}
