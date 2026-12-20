import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/portal_link/data/repositories/portal_link_repository_impl.dart';
import '../../features/portal_link/domain/repositories/portal_link_repository.dart';
import 'auth_providers.dart';

final portalLinkRepositoryProvider = Provider<PortalLinkRepository>(
  (ref) => DioPortalLinkRepository(ref.watch(apiDioProvider)),
);
