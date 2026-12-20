import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../customers/domain/entities/customer_entities.dart';
import '../../../orders/domain/entities/order_entities.dart';
import '../../domain/entities/vehicle_entities.dart';

final vehicleProvider = FutureProvider.autoDispose.family<Vehicle, String>(
  (ref, id) => ref.watch(vehiclesRepositoryProvider).get(id),
);

final vehicleReadingsProvider = FutureProvider.autoDispose
    .family<List<MileageReading>, String>(
      (ref, id) => ref.watch(vehiclesRepositoryProvider).readings(id),
    );

/// Órdenes de un vehículo, la más reciente primero (hasta 20).
final vehicleOrdersProvider = FutureProvider.autoDispose
    .family<List<OrderSummary>, String>((ref, id) async {
      final page = await ref
          .watch(ordersRepositoryProvider)
          .list(vehicleId: id, limit: 20);
      return page.items;
    });

final customerProvider = FutureProvider.autoDispose.family<Customer, String>(
  (ref, id) => ref.watch(customersRepositoryProvider).get(id),
);

final customerVehiclesProvider = FutureProvider.autoDispose
    .family<List<Vehicle>, String>(
      (ref, id) => ref.watch(vehiclesRepositoryProvider).byCustomer(id),
    );

/// Órdenes recientes de un cliente. La API no filtra órdenes por cliente: se arman desde sus
/// vehículos (hasta 5, 5 órdenes cada uno) y se muestran las 8 más nuevas.
final customerOrdersProvider = FutureProvider.autoDispose
    .family<List<OrderSummary>, String>((ref, id) async {
      final vehicles = await ref.watch(customerVehiclesProvider(id).future);
      final repo = ref.watch(ordersRepositoryProvider);
      final pages = await Future.wait([
        for (final v in vehicles.take(5)) repo.list(vehicleId: v.id, limit: 5),
      ]);
      final all = [for (final p in pages) ...p.items]
        ..sort((a, b) => b.number.compareTo(a.number));
      return all.take(8).toList();
    });
