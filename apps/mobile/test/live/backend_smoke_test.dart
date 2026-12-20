// Prueba de humo CONTRA EL BACKEND LOCAL (opt-in). No corre en CI ni en `flutter test` normal.
//
//   cd GestionTM && pnpm local:up                       # backend + datos de demo
//   cd GestionTM_App/apps/mobile
//   LIVE_API_URL=http://localhost:3000/api/v1 flutter test test/live
//
// Crea UNA orden de prueba ("PRUEBA APP MÓVIL") en el taller de demo, la recorre con el mismo stack
// que usa la app (puente de cookie, refresh, interceptor, repositorio) y la deja CANCELADA.
// Usuarios del seed de `packages/db/prisma/seed.ts`.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestiontm_mobile/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:gestiontm_mobile/features/auth/data/interceptors/auth_interceptor.dart';
import 'package:gestiontm_mobile/features/auth/domain/entities/auth_entities.dart';
import 'package:gestiontm_mobile/features/auth/data/datasources/refresh_token_stores.dart';
import 'package:gestiontm_mobile/features/auth/domain/usecases/session_manager.dart';
import 'package:gestiontm_mobile/core/config/app_config.dart';
import 'package:gestiontm_mobile/core/network/api_client.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/domain/work_order_status.dart';
import 'package:gestiontm_mobile/features/orders/domain/logic/items_edit.dart';
import 'package:gestiontm_mobile/features/evidence/domain/usecases/upload_engine.dart';
import 'package:gestiontm_mobile/features/evidence/domain/repositories/upload_ports.dart';
import 'package:gestiontm_mobile/features/evidence/data/repositories/evidence_repository_impl.dart';
import 'package:gestiontm_mobile/features/evidence/domain/entities/evidence_entities.dart';
import 'package:gestiontm_mobile/features/evidence/data/datasources/platform_adapters.dart';
import 'package:gestiontm_mobile/features/customers/data/repositories/customers_repository_impl.dart';
import 'package:gestiontm_mobile/features/orders/domain/logic/new_order_form.dart';
import 'package:gestiontm_mobile/features/orders/domain/usecases/new_order_submitter.dart';
import 'package:gestiontm_mobile/features/dashboard/presentation/providers/dashboard_controller.dart';
import 'package:gestiontm_mobile/features/documents/data/repositories/documents_repository_impl.dart';
import 'package:gestiontm_mobile/features/notifications/domain/logic/notification_text.dart';
import 'package:gestiontm_mobile/features/notifications/data/repositories/notifications_repository_impl.dart';
import 'package:gestiontm_mobile/features/estimates/domain/logic/estimate_editor_model.dart';
import 'package:gestiontm_mobile/features/estimates/data/repositories/estimates_repository_impl.dart';
import 'package:gestiontm_mobile/features/estimates/domain/entities/estimate_entities.dart';
import 'package:gestiontm_mobile/features/portal_link/data/repositories/portal_link_repository_impl.dart';
import 'package:gestiontm_mobile/features/search/data/repositories/search_repository_impl.dart';
import 'package:gestiontm_mobile/features/vehicles/data/repositories/vehicles_repository_impl.dart';
import 'package:gestiontm_mobile/features/workshop/data/repositories/members_repository_impl.dart';
import 'package:gestiontm_mobile/features/reception/data/repositories/reception_repository_impl.dart';
import 'package:gestiontm_mobile/features/reception/domain/entities/reception_draft.dart';
import 'package:gestiontm_mobile/features/reception/domain/entities/reception_model.dart';
import 'package:gestiontm_mobile/features/reception/domain/usecases/reception_signer.dart';
import 'package:gestiontm_mobile/features/orders/data/repositories/orders_repository_impl.dart';

import '../support/upload_fakes.dart';

import 'package:gestiontm_mobile/core/utils/idempotency_keys.dart';
import 'package:gestiontm_mobile/domain/item_kind.dart';
import 'package:gestiontm_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:gestiontm_mobile/features/documents/domain/entities/order_document.dart';
import 'package:gestiontm_mobile/features/notifications/domain/entities/notification_entities.dart';
import 'package:gestiontm_mobile/features/orders/domain/entities/order_requests.dart';
import 'package:gestiontm_mobile/features/auth/domain/entities/auth_state.dart';

/// Limpieza de mejor esfuerzo: se registra con `addTearDown` apenas se crean los datos, así una falla
/// a mitad de la prueba no deja órdenes abiertas ni clientes/vehículos de prueba en la base local.
void _cleanupAfter(
  Dio ownerDio, {
  required String orderId,
  String? vehicleId,
  String? customerId,
}) {
  addTearDown(() async {
    try {
      final res = await ownerDio.get<Map<String, dynamic>>(
        '/work-orders/$orderId',
      );
      final status = res.data!['status'];
      if (status != 'CANCELLED' && status != 'DELIVERED') {
        await ownerDio.post<void>(
          '/work-orders/$orderId/status',
          data: {'toStatus': 'CANCELLED'},
          options: Options(headers: {'If-Match': '${res.data!['version']}'}),
        );
      }
    } catch (_) {}
    for (final path in [
      if (vehicleId != null) '/vehicles/$vehicleId',
      if (customerId != null) '/customers/$customerId',
    ]) {
      try {
        await ownerDio.delete<void>(path);
      } catch (_) {}
    }
  });
}

final _url = Platform.environment['LIVE_API_URL'];

/// Una sesión por usuario para toda la corrida: el login está limitado a 5 por minuto por correo
/// (`RATE_LIMITED`) y estas pruebas, juntas, harían más.
final Map<String, SessionManager> _sessions = {};

Future<SessionManager> _shared(
  String email,
  AuthRepository authRepository,
) async {
  final existing = _sessions[email];
  if (existing != null) return existing;
  final m = SessionManager(
    api: authRepository,
    store: InMemoryRefreshTokenStore(),
  );
  await m.login(email, 'Taller1234!');
  return _sessions[email] = m;
}

Dio _authedDio(AppConfig config, SessionManager session) => createDio(
  config,
  interceptors: (d) => [AuthInterceptor(session: session, dio: d)],
);

void main() {
  _receptionTest();
  _newOrderTest();
  _phase6Test();
  _estimateTest();
  test(
    'recorrido real: sesión, lectura y escrituras del mecánico',
    () async {
      final config = AppConfig(flavor: Flavor.dev, apiBaseUrl: _url!);
      final authRepository = DioAuthRepository(createDio(config));

      // --- Preparación como dueño: una orden asignada al técnico ---
      final ownerToken = (await _shared(
        'owner-a@taller-a.test',
        authRepository,
      )).accessToken!;
      final admin = Dio(
        BaseOptions(
          baseUrl: _url!,
          headers: {'Authorization': 'Bearer $ownerToken'},
        ),
      );

      final probe = await _shared('tecnico-a@taller-a.test', authRepository);
      final existing = await DioOrdersRepository(_authedDio(config, probe))
          .list(assigned: 'me', limit: 1);
      final membershipId = existing.items.first.assignee!.membershipId;

      final vehicles = await admin.get<Map<String, dynamic>>(
        '/vehicles',
        queryParameters: {'limit': 1},
      );
      final vehicle =
          (vehicles.data!['items'] as List).first as Map<String, dynamic>;
      final created = await admin.post<Map<String, dynamic>>(
        '/work-orders',
        data: {
          'vehicleId': vehicle['id'],
          'customerId':
              (vehicle['customer'] as Map)['id'] ?? vehicle['customerId'],
          'customerComplaint': 'PRUEBA APP MÓVIL (se puede borrar)',
        },
      );
      final id = created.data!['id'] as String;
      await admin.put<void>(
        '/work-orders/$id/assignee',
        data: {'membershipId': membershipId},
      );

      // --- Como mecánico, con el stack de la app ---
      final store = InMemoryRefreshTokenStore();
      final session = SessionManager(api: authRepository, store: store);
      await session.login('tecnico-a@taller-a.test', 'Taller1234!');
      final auth = session.state.value as AuthAuthenticated;
      expect(auth.role, MembershipRole.technician);
      expect(auth.me.can('work_orders.change_status'), isTrue);
      expect(auth.me.can('work_orders.approval_override'), isFalse);

      final repo = DioOrdersRepository(_authedDio(config, session));

      // Refresh real con el puente de cookie; la sesión sigue sirviendo.
      expect(await session.refreshAccessToken(), RefreshOutcome.ok);

      var order = await repo.get(id);
      expect(order.status, WorkOrderStatus.received);
      expect(order.allowedTransitions, contains(WorkOrderStatus.diagnosing));

      // Resumen: parche parcial; null borra.
      order = await repo.update(
        id,
        version: order.version,
        patch: const OrderPatch({
          'diagnosis': 'Diagnóstico de prueba',
          'publicNote': 'Nota de prueba',
        }),
      );
      expect(order.diagnosis, 'Diagnóstico de prueba');
      order = await repo.update(
        id,
        version: order.version,
        patch: const OrderPatch({'publicNote': null}),
      );
      expect(order.publicNote, isNull);
      expect(order.diagnosis, 'Diagnóstico de prueba');

      // Ítems: reemplazo total y luego conservar ids.
      final r1 = await repo.setItems(
        id,
        version: order.version,
        items: itemsPayload([
          EditableItem(description: 'Cambio de aceite', quantityText: '1'),
          EditableItem(
            kind: ItemKind.part,
            description: 'Filtro',
            quantityText: '2,5',
          ),
        ]),
      );
      expect(r1.items.map((i) => i.description), [
        'Cambio de aceite',
        'Filtro',
      ]);
      expect(r1.items[1].quantity, 2.5);
      order = await repo.get(id);
      expect(order.version, r1.version);
      final r2 = await repo.setItems(
        id,
        version: order.version,
        items: itemsPayload([
          EditableItem.fromItem(r1.items.first)
            ..description = 'Cambio de aceite y filtro',
        ]),
      );
      expect(r2.items.single.id, r1.items.first.id);
      order = await repo.get(id);

      // 412 con currentVersion.
      await expectLater(
        repo.update(
          id,
          version: order.version - 1,
          patch: const OrderPatch({'diagnosis': 'x'}),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.status, 'status', 412)
              .having(
                (e) => e.extensions['currentVersion'],
                'currentVersion',
                order.version,
              ),
        ),
      );

      // Estado: válida, inválida (con allowed) y override prohibido.
      order = await repo.changeStatus(
        id,
        to: WorkOrderStatus.diagnosing,
        version: order.version,
        note: 'Revisión',
      );
      expect(order.status, WorkOrderStatus.diagnosing);
      await expectLater(
        repo.changeStatus(
          id,
          to: WorkOrderStatus.delivered,
          version: order.version,
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'INVALID_TRANSITION')
              .having((e) => e.extensions['allowed'], 'allowed', isA<List>()),
        ),
      );
      await expectLater(
        repo.changeStatus(
          id,
          to: WorkOrderStatus.awaitingApproval,
          version: order.version,
          approvalOverride: true,
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'APPROVAL_OVERRIDE_FORBIDDEN',
          ),
        ),
      );

      // Cierre: se cancela la orden de prueba (y queda cerrada para edición).
      order = await repo.changeStatus(
        id,
        to: WorkOrderStatus.cancelled,
        version: order.version,
        publicNote: 'Prueba terminada',
      );
      expect(order.status, WorkOrderStatus.cancelled);
      expect(order.allowedTransitions, isEmpty);
      await expectLater(
        repo.update(
          id,
          version: order.version,
          patch: const OrderPatch({'diagnosis': 'y'}),
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'WORK_ORDER_CLOSED',
          ),
        ),
      );

      // Historial (más antiguo primero).
      final history = await repo.history(id);
      expect(history.map((h) => h.toStatus), [
        WorkOrderStatus.received,
        WorkOrderStatus.diagnosing,
        WorkOrderStatus.cancelled,
      ]);
      expect(history[1].note, 'Revisión');
      // ignore: avoid_print
      print('Orden de prueba OT-${order.number} (id $id) quedó CANCELADA.');

      // Logout real: la credencial deja de servir.
      final token = await store.read();
      await session.logout();
      await expectLater(
        authRepository.refresh(token!),
        throwsA(isA<ApiException>()),
      );
    },
    skip: _url == null
        ? 'Definí LIVE_API_URL para correr contra el backend local.'
        : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'fotos reales: subida a GCS emulado, procesamiento, gestión y rechazo por tipo falso',
    () async {
      final config = AppConfig(flavor: Flavor.dev, apiBaseUrl: _url!);
      final authRepository = DioAuthRepository(createDio(config));

      // Orden de prueba asignada al técnico (la crea el dueño).
      final owner = await _shared('owner-a@taller-a.test', authRepository);
      final admin = Dio(
        BaseOptions(
          baseUrl: _url!,
          headers: {'Authorization': 'Bearer ${owner.accessToken}'},
        ),
      );
      final probe = await _shared('tecnico-a@taller-a.test', authRepository);
      final membershipId = (await DioOrdersRepository(
        _authedDio(config, probe),
      ).list(assigned: 'me', limit: 1)).items.first.assignee!.membershipId;
      final vehicle =
          ((await admin.get<Map<String, dynamic>>(
                        '/vehicles',
                        queryParameters: {'limit': 1},
                      )).data!['items']
                      as List)
                  .first
              as Map<String, dynamic>;
      final created = await admin.post<Map<String, dynamic>>(
        '/work-orders',
        data: {
          'vehicleId': vehicle['id'],
          'customerId':
              (vehicle['customer'] as Map)['id'] ?? vehicle['customerId'],
          'customerComplaint': 'PRUEBA FOTOS APP MÓVIL (se puede borrar)',
        },
      );
      final orderId = created.data!['id'] as String;
      await admin.put<void>(
        '/work-orders/$orderId/assignee',
        data: {'membershipId': membershipId},
      );

      // Como mecánico, con el stack real de fotos.
      final session = await _shared('tecnico-a@taller-a.test', authRepository);
      final dio = _authedDio(config, session);
      final evidence = DioEvidenceRepository(dio);
      final store = InMemoryUploadQueueStore();
      final engine = UploadEngine(
        store: store,
        api: evidence,
        transport: DioUploadTransport(),
        preparer: FlutterImagePreparer(),
        connectivity: _AlwaysOnline(),
        files: const DartFileOps(),
        identity: () => 'tecnico/live',
      );
      final tmp = await Directory.systemTemp.createTemp('gestiontm_live_');
      addTearDown(() async {
        engine.dispose();
        await tmp.delete(recursive: true);
      });
      final completed = <UploadCompleted>[];
      engine.completed.listen(completed.add);

      // --- Subida feliz: PNG válido de 64x64, etapa Diagnóstico, visible para el cliente ---
      final png = File('${tmp.path}/prueba.png')
        ..writeAsBytesSync(_png(64, 64));
      await engine.enqueue(
        EnqueueRequest(
          orderId: orderId,
          path: png.path,
          fileName: 'prueba.png',
          mimeType: 'image/png',
          sizeBytes: png.lengthSync(),
          stage: EvidenceStage.diagnosis,
          visibility: EvidenceVisibility.shared,
        ),
      );
      await engine.idle();
      expect(
        await store.all('tecnico/live'),
        isEmpty,
        reason: 'la subida debía completarse',
      );
      expect(completed, hasLength(1));
      expect(
        png.existsSync(),
        isFalse,
        reason: 'el archivo local se limpia al terminar',
      );

      var items = await evidence.list(orderId);
      expect(items, hasLength(1));
      final id = items.single.id;
      expect(items.single.stage, EvidenceStage.diagnosis);
      expect(items.single.visibility, EvidenceVisibility.shared);
      expect(items.single.mimeType, 'image/png');
      expect(items.single.uploadedByUserId, isNotEmpty);

      // El worker genera la miniatura: PROCESSING -> ACTIVE (isThumbnail).
      final deadline = DateTime.now().add(const Duration(seconds: 60));
      while (!(items.single.status == EvidenceStatus.active &&
          items.single.isThumbnail)) {
        if (DateTime.now().isAfter(deadline)) {
          fail(
            'El worker no procesó la imagen en 60 s (¿está corriendo? estado: ${items.single.status})',
          );
        }
        await Future<void>.delayed(const Duration(seconds: 3));
        items = await evidence.list(orderId);
      }
      // La URL firmada de lectura sirve una miniatura WebP.
      final bytes = (await Dio().get<List<int>>(
        items.single.previewUrl,
        options: Options(responseType: ResponseType.bytes),
      )).data!;
      expect(ascii.decode(bytes.sublist(0, 4)), 'RIFF');
      expect(ascii.decode(bytes.sublist(8, 12)), 'WEBP');

      // --- Gestión: descripción, visibilidad individual y masiva ---
      await evidence.update(id, caption: 'Rótula rota');
      await evidence.update(id, visibility: EvidenceVisibility.internal);
      items = await evidence.list(orderId);
      expect(items.single.caption, 'Rótula rota');
      expect(items.single.visibility, EvidenceVisibility.internal);
      expect(
        await evidence.bulkVisibility(orderId, [id], EvidenceVisibility.shared),
        1,
      );
      await evidence.update(id, clearCaption: true);
      items = await evidence.list(orderId);
      expect(items.single.visibility, EvidenceVisibility.shared);
      expect(items.single.caption, isNull);

      // --- Archivo con tipo falso: el servidor lo rechaza al confirmar -> falla permanente ---
      final fake = File('${tmp.path}/falsa.jpg')
        ..writeAsBytesSync(utf8.encode('esto no es una imagen'));
      final job = await engine.enqueue(
        EnqueueRequest(
          orderId: orderId,
          path: fake.path,
          fileName: 'falsa.jpg',
          mimeType: 'image/jpeg',
          sizeBytes: fake.lengthSync(),
          stage: EvidenceStage.repair,
          visibility: EvidenceVisibility.internal,
        ),
      );
      await engine.idle();
      final failed = (await store.get(job.id))!;
      expect(failed.isFailed, isTrue);
      expect(failed.errorCode, 'EVIDENCE_MIME_MISMATCH');
      expect(failed.errorMessage, contains('no es una imagen válida'));
      await engine.discard(job.id);
      expect(await store.all('tecnico/live'), isEmpty);

      // --- Borrado (autor, < 24 h) ---
      await evidence.delete(id);
      expect(await evidence.list(orderId), isEmpty);

      // Cierre: la orden de prueba queda cancelada.
      final repo = DioOrdersRepository(dio);
      final o = await repo.get(orderId);
      await repo.changeStatus(
        orderId,
        to: WorkOrderStatus.cancelled,
        version: o.version,
      );
      // ignore: avoid_print
      print(
        'Orden de prueba (fotos) OT-${o.number} (id $orderId) quedó CANCELADA.',
      );
    },
    skip: _url == null
        ? 'Definí LIVE_API_URL para correr contra el backend local.'
        : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

void _receptionTest() {
  test(
    'recepción real: guardar, leer como mecánico, conflicto 412, firmar y quedar inmutable',
    () async {
      final config = AppConfig(flavor: Flavor.dev, apiBaseUrl: _url!);
      final authRepository = DioAuthRepository(createDio(config));

      // El dueño tiene reception.write; el mecánico solo reception.read.
      final owner = await _shared('owner-a@taller-a.test', authRepository);
      expect(
        (owner.state.value as AuthAuthenticated).me.can('reception.write'),
        isTrue,
      );
      final tech = await _shared('tecnico-a@taller-a.test', authRepository);
      final techMe = (tech.state.value as AuthAuthenticated).me;
      expect(techMe.can('reception.read'), isTrue);
      expect(
        techMe.can('reception.write'),
        isFalse,
        reason: 'B4 pendiente: el mecánico aún no escribe',
      );

      final ownerDio = _authedDio(config, owner);
      final techDio = _authedDio(config, tech);
      final membershipId = (await DioOrdersRepository(
        techDio,
      ).list(assigned: 'me', limit: 1)).items.first.assignee!.membershipId;
      final vehicle =
          ((await ownerDio.get<Map<String, dynamic>>(
                        '/vehicles',
                        queryParameters: {'limit': 1},
                      )).data!['items']
                      as List)
                  .first
              as Map<String, dynamic>;
      final created = await ownerDio.post<Map<String, dynamic>>(
        '/work-orders',
        data: {
          'vehicleId': vehicle['id'],
          'customerId':
              (vehicle['customer'] as Map)['id'] ?? vehicle['customerId'],
          'customerComplaint': 'PRUEBA RECEPCIÓN APP MÓVIL (se puede borrar)',
        },
      );
      final orderId = created.data!['id'] as String;
      await ownerDio.put<void>(
        '/work-orders/$orderId/assignee',
        data: {'membershipId': membershipId},
      );

      final ownerApi = DioReceptionRepository(ownerDio);
      final techApi = DioReceptionRepository(techDio);

      // Sin recepción todavía.
      var r = await ownerApi.get(orderId);
      expect(r.exists, isFalse);
      expect(r.version, 0);

      // El mecánico NO puede escribirla (hoy): la API responde 403.
      await expectLater(
        techApi.save(
          orderId,
          version: 0,
          draft: const ReceptionDraft(mileage: '1'),
        ),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );

      // Guardar (PUT, If-Match 0) con checklist, daños, combustible, km y objetos.
      final draft =
          const ReceptionDraft(
                mileage: '150000',
                fuel: 5,
                belongings: '  Cargador de celular  ',
              )
              .withState(ChecklistKey.luces, ChecklistState.attention)
              .withNote(ChecklistKey.luces, 'Falta una luz')
              .withState(ChecklistKey.radio, ChecklistState.ok)
              .copyWith(
                damages: [
                  const Damage(
                    zone: DamageZone.front,
                    type: DamageType.scratch,
                    note: 'Paragolpes',
                  ),
                ],
              );
      final saved = await ownerApi.save(orderId, version: 0, draft: draft);
      r = saved.reception;
      expect(r.exists, isTrue);
      expect(r.version, 1);
      expect(r.mileage, 150000);
      expect(r.fuelLevel, 5);
      expect(r.belongings, 'Cargador de celular');
      expect(r.checklist[ChecklistKey.luces]!.note, 'Falta una luz');
      expect(r.checklist[ChecklistKey.radio]!.state, ChecklistState.ok);
      expect(r.checklist.length, 2);
      expect(r.damages.single.zone, DamageZone.front);
      expect(r.signed, isFalse);

      // El mecánico la lee igual (solo lectura).
      final seenByTech = await techApi.get(orderId);
      expect(seenByTech.version, 1);
      expect(seenByTech.checklist.length, 2);

      // Conflicto de versión: un segundo guardado con la versión vieja es 412.
      await expectLater(
        ownerApi.save(orderId, version: 0, draft: draft),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 412)),
      );

      // Reemplazo total con la versión vigente: lo que no se envía queda vacío.
      r = (await ownerApi.save(
        orderId,
        version: 1,
        draft: draft.copyWith(belongings: ''),
      )).reception;
      expect(r.version, 2);
      expect(r.belongings, isNull);

      // Firmar con el flujo de 3 pasos y un PNG real al emulador de GCS.
      final tmp = await Directory.systemTemp.createTemp('gestiontm_sig_');
      addTearDown(() => tmp.delete(recursive: true));
      final png = File('${tmp.path}/firma.png')
        ..writeAsBytesSync(_png(300, 100));
      final steps = <SignStep>[];
      final signer = ReceptionSigner(
        api: ownerApi,
        transport: DioUploadTransport(),
      );
      final signed = await signer.sign(
        orderId: orderId,
        version: r.version,
        signedByName: '  Juan Gómez  ',
        pngPath: png.path,
        pngSizeBytes: png.lengthSync(),
        onStep: steps.add,
      );
      expect(steps, [SignStep.preparing, SignStep.uploading, SignStep.signing]);
      expect(signed.signed, isTrue);
      expect(signed.signedByName, 'Juan Gómez');
      expect(signed.contentHash, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(signed.shortHash, hasLength(17));
      // La firma se sirve como PNG por URL firmada de lectura.
      final sigBytes = (await Dio().get<List<int>>(
        signed.signatureUrl!,
        options: Options(responseType: ResponseType.bytes),
      )).data!;
      expect(sigBytes.sublist(1, 4), ascii.encode('PNG'));

      // Inmutable: guardar o firmar de nuevo es 409 RECEPTION_ALREADY_SIGNED.
      await expectLater(
        ownerApi.save(orderId, version: signed.version, draft: draft),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'RECEPTION_ALREADY_SIGNED',
          ),
        ),
      );
      // El mecánico ve el acta firmada.
      final techView = await techApi.get(orderId);
      expect(techView.signed, isTrue);
      expect(techView.signedByName, 'Juan Gómez');

      // Cierre de la orden de prueba.
      final repo = DioOrdersRepository(ownerDio);
      final o = await repo.get(orderId);
      await repo.changeStatus(
        orderId,
        to: WorkOrderStatus.cancelled,
        version: o.version,
      );
      // ignore: avoid_print
      print(
        'Orden de prueba (recepción) OT-${o.number} (id $orderId) quedó CANCELADA con acta firmada.',
      );
    },
    skip: _url == null
        ? 'Definí LIVE_API_URL para correr contra el backend local.'
        : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

void _newOrderTest() {
  test(
    'nueva orden real: alta de cliente y vehículo, duplicados, idempotencia, aviso de km y permisos',
    () async {
      final config = AppConfig(flavor: Flavor.dev, apiBaseUrl: _url!);
      final authRepository = DioAuthRepository(createDio(config));
      final owner = await _shared('owner-a@taller-a.test', authRepository);
      final tech = await _shared('tecnico-a@taller-a.test', authRepository);
      final ownerDio = _authedDio(config, owner);
      final techDio = _authedDio(config, tech);

      NewOrderSubmitter submitterFor(Dio dio) => NewOrderSubmitter(
        customers: DioCustomersRepository(dio),
        vehicles: DioVehiclesRepository(dio),
        orders: DioOrdersRepository(dio),
      );
      final vehicles = DioVehiclesRepository(ownerDio);
      final orders = DioOrdersRepository(ownerDio);

      // Datos únicos por corrida.
      final n = DateTime.now().microsecondsSinceEpoch % 1000000;
      final plate = 'APP${n.toString().padLeft(6, '0')}';
      final phone =
          '099 ${(n % 1000).toString().padLeft(3, '0')} ${((n ~/ 1000) % 1000).toString().padLeft(3, '0')}';

      // 1) La matrícula nueva no existe todavía.
      expect(await vehicles.findByPlate(plate), isNull);

      // 2) El mecánico NO puede crear (hoy): ni el cliente ni la orden (B4 pendiente).
      final denied = await submitterFor(techDio).submit(
        NewOrderValues(
          plate: plate,
          customerFullName: 'Prueba App Móvil',
          customerPhone: phone,
        ),
        vehicle: null,
        mode: CustomerMode.newCustomer,
        picked: null,
        canAssign: false,
      );
      denied as SubmitFailure;
      expect(denied.stage, SubmitStage.customer);
      expect(denied.message, contains('permiso'));

      // 3) El dueño crea cliente + vehículo + orden en una sola secuencia (con km y motivo).
      final submitter = submitterFor(ownerDio);
      final ok = await submitter.submit(
        NewOrderValues(
          plate: plate.toLowerCase(),
          brand: 'Marca Prueba',
          model: 'Modelo',
          year: '2020',
          customerFullName: 'Prueba App Móvil (borrar)',
          customerPhone: phone,
          complaint: 'PRUEBA NUEVA ORDEN APP MÓVIL',
          mileage: '5000',
          promisedAt: promisedAtAtSixForTest(),
        ),
        vehicle: null,
        mode: CustomerMode.newCustomer,
        picked: null,
        canAssign: false,
      );
      ok as SubmitSuccess;
      final order = ok.created.order;
      expect(order.status, WorkOrderStatus.received);
      expect(order.customerComplaint, 'PRUEBA NUEVA ORDEN APP MÓVIL');
      expect(ok.vehicle.plate, plate, reason: 'la matrícula se normaliza');
      expect(ok.customerName, 'Prueba App Móvil (borrar)');
      expect(order.promisedAt, isNotNull);

      // 4) Ahora el vehículo existe, con su último km y el dueño.
      final found = (await vehicles.findByPlate(plate))!;
      expect(found.id, ok.vehicle.id);
      expect(found.brand, 'Marca Prueba');
      expect(found.year, 2020);
      expect(await vehicles.lastMileage(found.id), 5000);

      // 5) Aviso de "ya tiene una orden abierta": la lista filtra por vehículo.
      final open = (await orders.list(vehicleId: found.id)).items;
      expect(open.map((o) => o.id), contains(order.id));

      // 6) Matrícula duplicada: error mapeado al campo.
      final dup = await submitterFor(ownerDio).submit(
        NewOrderValues(
          plate: plate,
          customerFullName: 'Otro',
          customerPhone: phone,
        ),
        vehicle: null,
        mode: CustomerMode.existing,
        picked: PickedCustomer(
          id: found.customerId,
          fullName: 'Prueba',
          phone: null,
        ),
        canAssign: false,
      );
      dup as SubmitFailure;
      expect(dup.plateDuplicate, isTrue);
      expect(dup.fieldErrors['plate'], isNotNull);

      // 7) Idempotencia real: misma clave y mismo cuerpo = la MISMA orden; cuerpo distinto = 422.
      final key = IdempotencyKeys().keyFor('prueba-$n');
      final first = await orders.create(
        vehicleId: found.id,
        customerId: found.customerId,
        complaint: 'Segunda visita',
        mileage: 100, // menor al último registrado (5000)
        idempotencyKey: key,
      );
      expect(
        first.mileageDecreased,
        isTrue,
        reason: 'km menor al último: la API avisa',
      );
      final replay = await orders.create(
        vehicleId: found.id,
        customerId: found.customerId,
        complaint: 'Segunda visita',
        mileage: 100,
        idempotencyKey: key,
      );
      expect(
        replay.order.id,
        first.order.id,
        reason: 'reintento con la misma clave no duplica',
      );
      await expectLater(
        orders.create(
          vehicleId: found.id,
          customerId: found.customerId,
          complaint: 'Otro motivo',
          idempotencyKey: key,
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'IDEMPOTENCY_KEY_REUSED',
          ),
        ),
      );

      // 8) Asignación y lista de miembros (solo dueño/admin pueden listarlos).
      final members = await DioMembersRepository(ownerDio).activeMembers();
      final technician = members.firstWhere(
        (m) => m.role?.wire == 'TECHNICIAN',
      );
      await orders.assign(order.id, technician.membershipId);
      expect(
        (await orders.get(order.id)).assignee?.membershipId,
        technician.membershipId,
      );
      await expectLater(
        DioMembersRepository(techDio).activeMembers(),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );

      // Limpieza: se cancelan las órdenes y se borran vehículo y cliente de prueba.
      for (final id in [order.id, first.order.id]) {
        final o = await orders.get(id);
        await orders.changeStatus(
          id,
          to: WorkOrderStatus.cancelled,
          version: o.version,
        );
      }
      await ownerDio.delete<void>('/vehicles/${found.id}');
      await ownerDio.delete<void>('/customers/${found.customerId}');
      // ignore: avoid_print
      print(
        'Órdenes de prueba OT-${order.number} y OT-${first.order.number} CANCELADAS; vehículo $plate y cliente borrados.',
      );
    },
    skip: _url == null
        ? 'Definí LIVE_API_URL para correr contra el backend local.'
        : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

String promisedAtAtSixForTest() =>
    DateTime.now().toUtc().add(const Duration(days: 1)).toIso8601String();

void _phase6Test() {
  test(
    'fase 6 real: búsqueda, avisos del worker, PDFs, enlace de seguimiento, kilometraje y resumen',
    () async {
      final config = AppConfig(flavor: Flavor.dev, apiBaseUrl: _url!);
      final authRepository = DioAuthRepository(createDio(config));
      final owner = await _shared('owner-a@taller-a.test', authRepository);
      final tech = await _shared('tecnico-a@taller-a.test', authRepository);
      final ownerDio = _authedDio(config, owner);
      final techDio = _authedDio(config, tech);
      final ordersOwner = DioOrdersRepository(ownerDio);
      final ordersTech = DioOrdersRepository(techDio);

      // Datos propios de la prueba: cliente + vehículo + orden asignada al mecánico.
      final n = DateTime.now().microsecondsSinceEpoch % 1000000;
      final plate = 'FS6${n.toString().padLeft(6, '0')}';
      final phone =
          '099 ${(n % 1000).toString().padLeft(3, '0')} ${((n ~/ 1000) % 1000).toString().padLeft(3, '0')}';
      final customer = await DioCustomersRepository(ownerDio)
          .create(fullName: 'Fase Seis (borrar)', phone: phone);
      final vehicles = DioVehiclesRepository(ownerDio);
      final vehicle = await vehicles.create(
        customerId: customer.id,
        plate: plate,
        brand: 'Marca',
        model: 'Seis',
        year: 2021,
      );
      final members = await DioMembersRepository(ownerDio).activeMembers();
      final technician = members.firstWhere(
        (m) => m.role?.wire == 'TECHNICIAN',
      );
      final created = await ordersOwner.create(
        vehicleId: vehicle.id,
        customerId: customer.id,
        complaint: 'PRUEBA FASE 6',
        mileage: 1000,
        idempotencyKey: IdempotencyKeys().keyFor('f6-$n'),
      );
      final order = created.order;
      _cleanupAfter(
        ownerDio,
        orderId: order.id,
        vehicleId: vehicle.id,
        customerId: customer.id,
      );
      await ordersOwner.assign(order.id, technician.membershipId);

      // --- Búsqueda global (como mecánico): por patente y por número de orden ---
      final search = DioSearchRepository(techDio);
      final byPlate = await search.search(plate.toLowerCase());
      expect(byPlate.vehicles.map((v) => v.id), contains(vehicle.id));
      expect(byPlate.orders.map((o) => o.id), contains(order.id));
      final byNumber = await search.search(
        'OT-${order.number.toString().padLeft(6, '0')}',
      );
      expect(byNumber.orders.map((o) => o.number), contains(order.number));
      final byName = await search.search('Fase Seis');
      expect(byName.customers.map((c) => c.id), contains(customer.id));

      // --- Ficha del vehículo y del cliente ---
      final techVehicles = DioVehiclesRepository(techDio);
      expect((await techVehicles.get(vehicle.id)).plate, plate);
      expect((await techVehicles.byCustomer(customer.id)).map((v) => v.id), [
        vehicle.id,
      ]);
      final readings = await techVehicles.readings(vehicle.id);
      expect(readings.single.value, 1000);
      expect(
        readings.single.sourceLabel,
        'Recepción',
      ); // la orden registró el km de ingreso
      final lower = await techVehicles.addReading(
        vehicle.id,
        900,
      ); // el mecánico puede (todos los roles)
      expect(lower.decreased, isTrue);
      final higher = await techVehicles.addReading(vehicle.id, 1500);
      expect(higher.decreased, isFalse);
      expect((await techVehicles.readings(vehicle.id)).first.value, 1500);
      expect(
        (await DioCustomersRepository(techDio).get(customer.id)).fullName,
        'Fase Seis (borrar)',
      );
      expect(
        (await ordersTech.list(vehicleId: vehicle.id)).items.single.id,
        order.id,
      );

      // --- Avisos: el worker genera "te asignaron una orden" para el mecánico ---
      final notifications = DioNotificationsRepository(techDio);
      AppNotification? assigned;
      final deadline = DateTime.now().add(const Duration(seconds: 60));
      while (assigned == null) {
        final page = await notifications.list(unreadOnly: true);
        for (final x in page.items) {
          if (x.template == 'work-order-assigned' &&
              x.payload['workOrderId'] == order.id) {
            assigned = x;
          }
        }
        if (assigned == null) {
          if (DateTime.now().isAfter(deadline)) {
            fail('El worker no generó el aviso de asignación en 60 s');
          }
          await Future<void>.delayed(const Duration(seconds: 3));
        }
      }
      final view = describeNotification(assigned);
      expect(view.title, 'Te asignaron una orden');
      expect(view.orderId, order.id);
      expect(
        view.description,
        contains('OT-${order.number.toString().padLeft(6, '0')}'),
      );
      expect(view.description, contains(plate));
      final before = (await notifications.list(unreadOnly: true)).unreadCount;
      await notifications.markRead(assigned.id);
      expect(
        (await notifications.list(unreadOnly: true)).unreadCount,
        before - 1,
      );

      // --- PDFs: la orden y el acta de recepción (pendiente) se descargan con la sesión ---
      final docs = DioDocumentsRepository(techDio);
      final orderPdf = await docs.orderPdf(order.id, OrderDocument.order);
      expect(String.fromCharCodes(orderPdf.take(4)), '%PDF');
      final receptionPdf = await docs.orderPdf(
        order.id,
        OrderDocument.reception,
      );
      expect(String.fromCharCodes(receptionPdf.take(4)), '%PDF');

      // --- Enlace de seguimiento: dueño sí, mecánico no; idempotente por clave; revocable ---
      final portal = DioPortalLinkRepository(ownerDio);
      expect((await portal.status(order.id)).active, isFalse);
      final key = IdempotencyKeys().keyFor('portal-$n');
      final link = await portal.create(order.id, idempotencyKey: key);
      expect(link.url, contains('#'));
      expect(link.whatsappUrl, startsWith('https://wa.me/'));
      final again = await portal.create(order.id, idempotencyKey: key);
      expect(
        again.url,
        link.url,
        reason: 'misma clave = mismo enlace (el token se deriva de la clave)',
      );
      final status = await portal.status(order.id);
      expect(status.active, isTrue);
      expect(status.accessCount, 0);
      await expectLater(
        DioPortalLinkRepository(techDio)
            .create(order.id, idempotencyKey: IdempotencyKeys().keyFor('x$n')),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );
      final regenerated = await portal.create(
        order.id,
        idempotencyKey: IdempotencyKeys().keyFor('y$n'),
      );
      expect(
        regenerated.url,
        isNot(link.url),
        reason: 'una clave nueva genera otro enlace y anula el anterior',
      );
      await portal.revoke(order.id);
      expect((await portal.status(order.id)).active, isFalse);

      // --- Resumen del mecánico: la orden cuenta como "Recibida" ---
      final pages = {
        for (final st in openStatuses)
          st: await ordersTech.list(
            status: st,
            assigned: 'me',
            limit: dashboardPageSize,
          ),
      };
      final dash = buildDashboard(pages, DateTime.now().toUtc());
      expect(
        dash.counts[WorkOrderStatus.received]!.count,
        greaterThanOrEqualTo(1),
      );
      expect(
        pages[WorkOrderStatus.received]!.items.map((o) => o.id),
        contains(order.id),
      );

      // Limpieza.
      final o = await ordersOwner.get(order.id);
      await ordersOwner.changeStatus(
        order.id,
        to: WorkOrderStatus.cancelled,
        version: o.version,
      );
      await ownerDio.delete<void>('/vehicles/${vehicle.id}');
      await ownerDio.delete<void>('/customers/${customer.id}');
      // ignore: avoid_print
      print(
        'Fase 6: orden OT-${order.number} CANCELADA; vehículo $plate y cliente borrados.',
      );
    },
    skip: _url == null
        ? 'Definí LIVE_API_URL para correr contra el backend local.'
        : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

void _estimateTest() {
  test(
    'presupuesto real: crear, editar con el cálculo de la app, versiones, enviar, decidir y permisos',
    () async {
      final config = AppConfig(flavor: Flavor.dev, apiBaseUrl: _url!);
      final authRepository = DioAuthRepository(createDio(config));
      final owner = await _shared('owner-a@taller-a.test', authRepository);
      final tech = await _shared('tecnico-a@taller-a.test', authRepository);
      final ownerDio = _authedDio(config, owner);
      final techDio = _authedDio(config, tech);
      final orders = DioOrdersRepository(ownerDio);
      final repo = DioEstimatesRepository(ownerDio);

      // Datos propios: cliente + vehículo + orden.
      final n = DateTime.now().microsecondsSinceEpoch % 1000000;
      final plate = 'PR7${n.toString().padLeft(6, '0')}';
      final phone =
          '099 ${(n % 1000).toString().padLeft(3, '0')} ${((n ~/ 1000) % 1000).toString().padLeft(3, '0')}';
      final customer = await DioCustomersRepository(ownerDio)
          .create(fullName: 'Presupuesto Siete (borrar)', phone: phone);
      final vehicle = await DioVehiclesRepository(ownerDio).create(
        customerId: customer.id,
        plate: plate,
        brand: 'Marca',
        model: 'Siete',
      );
      final order = (await orders.create(
        vehicleId: vehicle.id,
        customerId: customer.id,
        complaint: 'PRUEBA FASE 7',
        idempotencyKey: IdempotencyKeys().keyFor('f7-$n'),
      )).order;
      _cleanupAfter(
        ownerDio,
        orderId: order.id,
        vehicleId: vehicle.id,
        customerId: customer.id,
      );
      // Un trabajo en la orden para probar "con los trabajos de la orden" y la copia al aprobar.
      await orders.setItems(
        order.id,
        version: order.version,
        items: [
          {
            'kind': 'LABOR',
            'description': 'Cambio de rótula',
            'quantity': 1,
            'done': false,
          },
        ],
      );

      expect(await repo.list(order.id), isEmpty);

      // --- Crear el borrador (y solo uno por orden) ---
      final draft = await repo.create(
        order.id,
        idempotencyKey: IdempotencyKeys().keyFor('c-$n'),
      );
      expect(draft.status, EstimateStatus.draft);
      expect(draft.version, 1);
      expect(draft.items, isEmpty);
      expect(draft.currency.code, isNotEmpty);
      await expectLater(
        repo.create(
          order.id,
          idempotencyKey: IdempotencyKeys().keyFor('c2-$n'),
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'ESTIMATE_DRAFT_EXISTS',
          ),
        ),
      );

      // --- Editar con el MODELO DE LA APP; el servidor debe dar los mismos totales ---
      final values = EditorValues(
        validUntil: validUntilToDay(
          DateTime.now()
              .toUtc()
              .add(const Duration(days: 20))
              .toIso8601String(),
        ),
        notes: 'Presupuesto de prueba',
        items: [
          EditorItem(
            description: 'Mano de obra',
            quantity: '2',
            unitPrice: '1000',
            discount: '10',
          ),
          EditorItem(
            kind: ItemKind.part,
            description: 'Rótula',
            quantity: '1,5',
            unitPrice: '333,33',
            discount: '7,25',
          ),
          EditorItem(
            kind: ItemKind.part,
            description: 'Tornillo',
            quantity: '3',
            unitPrice: '0,15',
            taxRate: '0.1',
          ),
          EditorItem(
            kind: ItemKind.other,
            description: 'Medio centavo',
            quantity: '1',
            unitPrice: '0,05',
            taxRate: '0.1',
          ),
          EditorItem(
            kind: ItemKind.other,
            description: 'Exento',
            quantity: '1',
            unitPrice: '99,99',
            taxRate: '0',
          ),
        ],
      );
      expect(validateEditor(values).isValid, isTrue);
      final live = liveTotals(values.items)!;
      final saved = await repo.update(
        draft.id,
        rowVersion: draft.rowVersion,
        body: toUpdateBody(values),
      );
      expect(saved.items, hasLength(5));
      expect(saved.rowVersion, draft.rowVersion + 1);
      expect(saved.notes, 'Presupuesto de prueba');
      expect(saved.validUntil, isNotNull);
      expect(
        saved.subtotal,
        live.subtotal,
        reason: 'subtotal: app y servidor deben coincidir',
      );
      expect(
        saved.taxTotal,
        live.taxTotal,
        reason: 'IVA: app y servidor deben coincidir',
      );
      expect(
        saved.total,
        live.total,
        reason: 'total: app y servidor deben coincidir',
      );
      for (var i = 0; i < 5; i++) {
        expect(
          saved.items[i].lineTotal,
          lineTotalOf(values.items[i]),
          reason: 'línea $i',
        );
      }
      // Ida y vuelta: lo que devuelve el servidor se carga en el editor sin alterar nada.
      expect(sameEditorContent(toEditorValues(saved), values), isTrue);

      // --- Conflicto de versión ---
      await expectLater(
        repo.update(
          draft.id,
          rowVersion: draft.rowVersion,
          body: toUpdateBody(values),
        ),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 412)),
      );

      // --- Enviar: se congela (huella) y ya no se puede editar ---
      final sent = await repo.send(draft.id, rowVersion: saved.rowVersion);
      expect(sent.estimate.status, EstimateStatus.sent);
      expect(sent.estimate.contentHash, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(sent.estimate.sentAt, isNotNull);
      expect(
        sent.orderStatusChanged,
        isFalse,
        reason: 'la orden estaba en Recibida: no pasa sola',
      );
      expect(sent.orderNotMovedMessage, isNotNull);
      await expectLater(
        repo.update(
          draft.id,
          rowVersion: sent.estimate.rowVersion,
          body: toUpdateBody(values),
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'ESTIMATE_NOT_DRAFT',
          ),
        ),
      );

      // --- PDF del presupuesto ---
      final pdf = await DioDocumentsRepository(ownerDio).estimatePdf(draft.id);
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');

      // --- Versión 2: copia de la 1; al enviarla la 1 queda reemplazada ---
      final v2 = await repo.create(
        order.id,
        copyFromEstimateId: draft.id,
        idempotencyKey: IdempotencyKeys().keyFor('c3-$n'),
      );
      expect(v2.version, 2);
      expect(v2.items, hasLength(5));
      expect(v2.total, saved.total);
      final sent2 = await repo.send(v2.id, rowVersion: v2.rowVersion);
      final versions = await repo.list(order.id);
      expect(versions.map((v) => v.version), [
        2,
        1,
      ], reason: 'la más nueva primero');
      expect(
        versions.firstWhere((v) => v.version == 1).status,
        EstimateStatus.superseded,
      );

      // --- Registrar la respuesta del cliente: al aprobar los trabajos pasan a la orden ---
      final key = IdempotencyKeys().keyFor('d-$n');
      final decided = await repo.decide(
        v2.id,
        approved: true,
        channel: DecisionChannel.phone,
        decidedByName: 'Juan Gómez',
        idempotencyKey: key,
      );
      expect(decided.estimate.status, EstimateStatus.approved);
      expect(decided.estimate.decision!.approved, isTrue);
      expect(decided.estimate.decision!.channel, DecisionChannel.phone);
      expect(decided.estimate.decision!.decidedByName, 'Juan Gómez');
      expect(decided.estimate.decision!.acceptedTotal, saved.total);
      expect(decided.copiedItems, 5);
      expect(
        (await orders.get(order.id)).items.length,
        greaterThanOrEqualTo(5),
      );
      // La misma clave repite la respuesta; otra decisión sobre un presupuesto ya decidido es 409.
      final replay = await repo.decide(
        v2.id,
        approved: true,
        channel: DecisionChannel.phone,
        decidedByName: 'Juan Gómez',
        idempotencyKey: key,
      );
      expect(replay.estimate.status, EstimateStatus.approved);
      await expectLater(
        repo.decide(
          v2.id,
          approved: false,
          channel: DecisionChannel.inPerson,
          decidedByName: 'Juan',
          idempotencyKey: IdempotencyKeys().keyFor('d2-$n'),
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'ESTIMATE_NOT_PENDING',
          ),
        ),
      );
      expect(sent2.estimate.contentHash, isNotNull);

      // --- El mecánico NO tiene acceso a ningún presupuesto (decisión de producto pendiente) ---
      final techRepo = DioEstimatesRepository(techDio);
      for (final call in [
        () => techRepo.list(order.id),
        () => techRepo.get(v2.id),
        () => DioDocumentsRepository(techDio).estimatePdf(v2.id),
      ]) {
        await expectLater(
          call(),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'ESTIMATE_FORBIDDEN',
            ),
          ),
        );
      }

      // Limpieza.
      final o = await orders.get(order.id);
      await orders.changeStatus(
        order.id,
        to: WorkOrderStatus.cancelled,
        version: o.version,
      );
      await ownerDio.delete<void>('/vehicles/${vehicle.id}');
      await ownerDio.delete<void>('/customers/${customer.id}');
      // ignore: avoid_print
      print(
        'Fase 7: orden OT-${order.number} CANCELADA; vehículo $plate y cliente borrados.',
      );
    },
    skip: _url == null
        ? 'Definí LIVE_API_URL para correr contra el backend local.'
        : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

class _AlwaysOnline implements ConnectivityMonitor {
  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> get onlineChanges => const Stream.empty();
}

/// PNG RGB válido (gradiente) de [w]x[h], sin dependencias.
Uint8List _png(int w, int h) {
  final raw = BytesBuilder();
  for (var y = 0; y < h; y++) {
    raw.addByte(0); // filtro "none"
    for (var x = 0; x < w; x++) {
      raw.add([x * 255 ~/ w, y * 255 ~/ h, 128]);
    }
  }
  final out = BytesBuilder()
    ..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    out
      ..add(_u32(data.length))
      ..add(body)
      ..add(_u32(_crc32(body)));
  }

  chunk('IHDR', [..._u32(w), ..._u32(h), 8, 2, 0, 0, 0]);
  chunk('IDAT', ZLibCodec().encode(raw.toBytes()));
  chunk('IEND', const []);
  return out.toBytes();
}

List<int> _u32(int v) => [
  (v >> 24) & 255,
  (v >> 16) & 255,
  (v >> 8) & 255,
  v & 255,
];

int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c ^= b;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1);
    }
  }
  return c ^ 0xFFFFFFFF;
}
