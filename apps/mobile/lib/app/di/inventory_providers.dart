import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/inventory/data/repositories/parts_repository_impl.dart';
import '../../features/inventory/domain/repositories/parts_repository.dart';
import 'auth_providers.dart';

final partsRepositoryProvider = Provider<PartsRepository>(
  (ref) => DioPartsRepository(ref.watch(apiDioProvider)),
);
