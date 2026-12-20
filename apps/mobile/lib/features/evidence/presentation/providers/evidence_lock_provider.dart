import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/domain/entities/permissions.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../../../reception/presentation/providers/reception_controller.dart';

/// ¿El cliente ya firmó la recepción de la orden? Sella las fotos de Ingreso. Sin permiso para ver la
/// recepción, o mientras no se sabe, se considera sin firmar: la API decide igual.
final receptionSignedProvider = Provider.autoDispose.family<bool, String>((
  ref,
  orderId,
) {
  if (!ref.watch(canProvider(Perm.receptionRead))) return false;
  return ref.watch(receptionProvider(orderId)).value?.signed ?? false;
});
