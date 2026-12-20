import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/workshop/data/repositories/members_repository_impl.dart';
import '../../features/workshop/domain/repositories/members_repository.dart';
import 'auth_providers.dart';

final membersRepositoryProvider = Provider<MembersRepository>(
  (ref) => DioMembersRepository(ref.watch(apiDioProvider)),
);
