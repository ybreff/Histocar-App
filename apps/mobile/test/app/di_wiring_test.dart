import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/app/providers.dart';
import 'package:gestiontm_mobile/core/config/app_config.dart';
import 'package:gestiontm_mobile/core/storage/app_database.dart';
import 'package:gestiontm_mobile/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:gestiontm_mobile/features/customers/data/repositories/customers_repository_impl.dart';
import 'package:gestiontm_mobile/features/documents/data/repositories/documents_repository_impl.dart';
import 'package:gestiontm_mobile/features/estimates/data/repositories/estimates_repository_impl.dart';
import 'package:gestiontm_mobile/features/evidence/data/datasources/drift_upload_queue_store.dart';
import 'package:gestiontm_mobile/features/evidence/data/repositories/evidence_repository_impl.dart';
import 'package:gestiontm_mobile/features/notifications/data/repositories/notifications_repository_impl.dart';
import 'package:gestiontm_mobile/features/orders/data/repositories/orders_repository_impl.dart';
import 'package:gestiontm_mobile/features/portal_link/data/repositories/portal_link_repository_impl.dart';
import 'package:gestiontm_mobile/features/reception/data/datasources/drift_reception_draft_store.dart';
import 'package:gestiontm_mobile/features/reception/data/repositories/reception_repository_impl.dart';
import 'package:gestiontm_mobile/features/search/data/repositories/search_repository_impl.dart';
import 'package:gestiontm_mobile/features/vehicles/data/repositories/vehicles_repository_impl.dart';
import 'package:gestiontm_mobile/features/workshop/data/repositories/members_repository_impl.dart';

/// Composition root real (sin overrides de repositorios): cada contrato de `domain` queda atado a
/// su implementación de `data`, y los clientes HTTP salen de la configuración de entorno.
void main() {
  late ProviderContainer container;
  late AppDatabase db;

  const config = AppConfig(
    flavor: Flavor.dev,
    apiBaseUrl: 'https://api.test/api/v1',
    apiConnectTimeout: Duration(seconds: 3),
  );

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        appDatabaseProvider.overrideWithValue(db),
      ],
    );
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('cada repositorio de domain se resuelve a su implementación Dio', () {
    expect(container.read(authRepositoryProvider), isA<DioAuthRepository>());
    expect(
      container.read(ordersRepositoryProvider),
      isA<DioOrdersRepository>(),
    );
    expect(
      container.read(customersRepositoryProvider),
      isA<DioCustomersRepository>(),
    );
    expect(
      container.read(vehiclesRepositoryProvider),
      isA<DioVehiclesRepository>(),
    );
    expect(
      container.read(membersRepositoryProvider),
      isA<DioMembersRepository>(),
    );
    expect(
      container.read(searchRepositoryProvider),
      isA<DioSearchRepository>(),
    );
    expect(
      container.read(notificationsRepositoryProvider),
      isA<DioNotificationsRepository>(),
    );
    expect(
      container.read(documentsRepositoryProvider),
      isA<DioDocumentsRepository>(),
    );
    expect(
      container.read(portalLinkRepositoryProvider),
      isA<DioPortalLinkRepository>(),
    );
    expect(
      container.read(estimatesRepositoryProvider),
      isA<DioEstimatesRepository>(),
    );
    expect(
      container.read(evidenceRepositoryProvider),
      isA<DioEvidenceRepository>(),
    );
    expect(
      container.read(receptionRepositoryProvider),
      isA<DioReceptionRepository>(),
    );
  });

  test('el almacenamiento local usa drift sobre la base compartida', () {
    expect(
      container.read(uploadQueueStoreProvider),
      isA<DriftUploadQueueStore>(),
    );
    expect(
      container.read(receptionDraftStoreProvider),
      isA<DriftReceptionDraftStore>(),
    );
  });

  test('los clientes HTTP toman la URL y los timeouts del entorno', () {
    final api = container.read(apiDioProvider);
    final auth = container.read(authDioProvider);

    expect(api.options.baseUrl, 'https://api.test/api/v1');
    expect(api.options.connectTimeout, const Duration(seconds: 3));
    expect(auth.options.baseUrl, 'https://api.test/api/v1');
    // El Dio autenticado lleva el interceptor de sesión; el de auth no (evita bucles de refresh).
    expect(api.interceptors.length, greaterThan(auth.interceptors.length));
  });

  test('el estado de sesión arranca desconocido y sin identidad', () {
    expect(container.read(meProvider), isNull);
    expect(container.read(sessionIdentityProvider), isNull);
  });
}
