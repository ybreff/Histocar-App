import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/app/app.dart';
import 'package:gestiontm_mobile/app/providers.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/saved_login_stores.dart';
import 'package:gestiontm_mobile/core/config/app_config.dart';

import 'auth_fixtures.dart';
import 'biometric_fakes.dart';
import 'customer_vehicle_fakes.dart';
import 'documents_portal_fakes.dart';
import 'estimates_repo_fake.dart';
import 'order_fixtures.dart';
import 'parts_fakes.dart';
import 'reception_fakes.dart';
import 'search_notification_fakes.dart';
import 'upload_fakes.dart';

import 'package:gestiontm_mobile/features/auth/data/mappers/auth_mappers.dart';

class TestApp {
  TestApp({
    FakeAuthRepository? api,
    InMemoryRefreshTokenStore? store,
    FakeOrdersRepository? repo,
    List<String>? permissions,
    String role = 'TECHNICIAN',
    MemoryEvidenceRepository? evidence,
    FakeReceptionRepository? reception,
    FakeCustomersRepository? customers,
    FakeVehiclesRepository? vehicles,
    FakeMembersRepository? members,
    FakeSearchRepository? search,
    FakeNotificationsRepository? notifications,
    FakePortalLinkRepository? portal,
    FakeEstimatesRepository? estimates,
    FakePartsRepository? parts,
    Map<String, String>? modules,
    FakeBiometricAuthenticator? biometric,
    InMemorySavedLoginStore? savedLogin,
  }) : api = api ?? FakeAuthRepository(),
       evidence = evidence ?? MemoryEvidenceRepository(),
       reception = reception ?? FakeReceptionRepository(),
       customers = customers ?? FakeCustomersRepository(),
       vehicles = vehicles ?? FakeVehiclesRepository(),
       members = members ?? FakeMembersRepository(),
       search = search ?? FakeSearchRepository(),
       notifications = notifications ?? FakeNotificationsRepository(),
       portal = portal ?? FakePortalLinkRepository(),
       estimates = estimates ?? FakeEstimatesRepository(),
       parts = parts ?? FakePartsRepository(),
       biometric = biometric ?? FakeBiometricAuthenticator(),
       savedLogin = savedLogin ?? InMemorySavedLoginStore(),
       store = store ?? InMemoryRefreshTokenStore(),
       repo = repo ?? FakeOrdersRepository([]) {
    if (permissions != null) {
      this.api.onMe = (_) async => meDataFromJson(
        meJson(role: role, permissions: permissions, modules: modules),
      );
    }
  }

  final FakeAuthRepository api;
  final InMemoryRefreshTokenStore store;
  final FakeOrdersRepository repo;
  final MemoryEvidenceRepository evidence;
  final FakeReceptionRepository reception;
  final FakeCustomersRepository customers;
  final FakeVehiclesRepository vehicles;
  final FakeMembersRepository members;
  final FakeSearchRepository search;
  final FakeNotificationsRepository notifications;
  final FakePortalLinkRepository portal;
  final FakeEstimatesRepository estimates;
  final FakePartsRepository parts;
  final FakeBiometricAuthenticator biometric;
  final InMemorySavedLoginStore savedLogin;
  final documents = FakeDocumentsRepository();
  final launcher = FakeFileLauncher();
  final drafts = InMemoryReceptionDraftStore();
  final exporter = FakeSignatureExporter();
  final queue = InMemoryUploadQueueStore();
  final capture = FakeCapture();
  final connectivity = FakeConnectivity();
  final files = FakeFiles();
  late final FakePreparer preparer = FakePreparer(files);
  final transport = FakeTransport((_, _, _) async {});

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(3200, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: (count, error) => null,
        overrides: [
          appConfigProvider.overrideWithValue(AppConfig.forFlavor(Flavor.dev)),
          authRepositoryProvider.overrideWithValue(api),
          refreshTokenStoreProvider.overrideWithValue(store),
          ordersRepositoryProvider.overrideWithValue(repo),
          evidenceRepositoryProvider.overrideWithValue(evidence),
          receptionRepositoryProvider.overrideWithValue(reception),
          customersRepositoryProvider.overrideWithValue(customers),
          vehiclesRepositoryProvider.overrideWithValue(vehicles),
          membersRepositoryProvider.overrideWithValue(members),
          searchRepositoryProvider.overrideWithValue(search),
          notificationsRepositoryProvider.overrideWithValue(notifications),
          portalLinkRepositoryProvider.overrideWithValue(portal),
          estimatesRepositoryProvider.overrideWithValue(estimates),
          partsRepositoryProvider.overrideWithValue(parts),
          biometricAuthenticatorProvider.overrideWithValue(biometric),
          savedLoginStoreProvider.overrideWithValue(savedLogin),
          documentsRepositoryProvider.overrideWithValue(documents),
          fileLauncherProvider.overrideWithValue(launcher),
          receptionDraftStoreProvider.overrideWithValue(drafts),
          signatureExporterProvider.overrideWithValue(exporter),
          uploadQueueStoreProvider.overrideWithValue(queue),
          captureServiceProvider.overrideWithValue(capture),
          connectivityMonitorProvider.overrideWithValue(connectivity),
          fileOpsProvider.overrideWithValue(files),
          imagePreparerProvider.overrideWithValue(preparer),
          uploadTransportProvider.overrideWithValue(transport),
        ],
        child: const GestionTmApp(),
      ),
    );
    await tester.pumpAndSettle();
  }
}
