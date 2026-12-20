import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/estimates/data/repositories/estimates_repository_impl.dart';
import '../../features/estimates/domain/repositories/estimates_repository.dart';
import 'auth_providers.dart';

final estimatesRepositoryProvider = Provider<EstimatesRepository>(
  (ref) => DioEstimatesRepository(ref.watch(apiDioProvider)),
);
