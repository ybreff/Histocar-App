import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/orders/data/repositories/orders_repository_impl.dart';
import '../../features/orders/domain/repositories/orders_repository.dart';
import 'auth_providers.dart';

final ordersRepositoryProvider = Provider<OrdersRepository>(
  (ref) => DioOrdersRepository(ref.watch(apiDioProvider)),
);
