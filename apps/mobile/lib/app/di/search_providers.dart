import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/search/data/repositories/search_repository_impl.dart';
import '../../features/search/domain/repositories/search_repository.dart';
import 'auth_providers.dart';

final searchRepositoryProvider = Provider<SearchRepository>(
  (ref) => DioSearchRepository(ref.watch(apiDioProvider)),
);
