import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/vehicles/data/repositories/vehicles_repository_impl.dart';
import '../../features/vehicles/domain/repositories/vehicles_repository.dart';
import 'auth_providers.dart';

final vehiclesRepositoryProvider = Provider<VehiclesRepository>(
  (ref) => DioVehiclesRepository(ref.watch(apiDioProvider)),
);
