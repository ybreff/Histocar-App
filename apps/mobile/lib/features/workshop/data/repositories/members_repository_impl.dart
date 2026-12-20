import 'package:dio/dio.dart';

import '../../../auth/domain/entities/auth_entities.dart';
import '../../../../core/network/api_client.dart';
import '../../domain/entities/member.dart';
import '../../domain/repositories/members_repository.dart';

class DioMembersRepository implements MembersRepository {
  DioMembersRepository(this._dio);

  final Dio _dio;

  @override
  Future<List<Member>> activeMembers() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/workshop/members');
      return [
        for (final m in res.data!['items'] as List)
          if ((m as Map<String, dynamic>)['active'] == true)
            Member(
              membershipId: m['id'] as String,
              fullName: m['fullName'] as String,
              role: MembershipRole.tryParse(m['role'] as String?),
            ),
      ];
    } catch (e) {
      throw mapDioError(e);
    }
  }
}
