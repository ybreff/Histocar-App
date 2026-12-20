import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../domain/entities/part.dart';

/// Un repuesto por id (`null` si ya no existe). Se comparte entre las filas que lo muestran.
final partProvider = FutureProvider.autoDispose.family<Part?, String>(
  (ref, id) => ref.watch(partsRepositoryProvider).get(id),
);

/// Búsqueda de repuestos activos; `q` vacío trae los primeros.
final partSearchProvider = FutureProvider.autoDispose
    .family<List<Part>, String>(
      (ref, q) => ref.watch(partsRepositoryProvider).search(q),
    );
