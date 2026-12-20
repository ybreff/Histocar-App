/// Composition root: cada módulo de `app/di/` cablea las implementaciones de `data` contra los
/// contratos de `domain`. La UI solo importa este barrel para obtener los providers.
library;

export 'di/core_providers.dart';
export 'di/auth_providers.dart';
export 'di/orders_providers.dart';
export 'di/customers_providers.dart';
export 'di/vehicles_providers.dart';
export 'di/workshop_providers.dart';
export 'di/evidence_providers.dart';
export 'di/reception_providers.dart';
export 'di/search_providers.dart';
export 'di/notifications_providers.dart';
export 'di/documents_providers.dart';
export 'di/portal_link_providers.dart';
export 'di/estimates_providers.dart';
export 'di/inventory_providers.dart';
