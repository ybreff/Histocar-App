import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/customers/data/repositories/customers_repository_impl.dart';
import '../../features/customers/domain/repositories/customers_repository.dart';
import 'auth_providers.dart';

final customersRepositoryProvider = Provider<CustomersRepository>(
  (ref) => DioCustomersRepository(ref.watch(apiDioProvider)),
);
