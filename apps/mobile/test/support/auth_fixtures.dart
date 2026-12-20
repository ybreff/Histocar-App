import 'package:gestiontm_mobile/features/auth/domain/entities/auth_entities.dart';
import 'package:gestiontm_mobile/core/error/api_exception.dart';
import 'package:gestiontm_mobile/features/auth/data/mappers/auth_mappers.dart';
import 'package:gestiontm_mobile/features/auth/domain/repositories/auth_repository.dart';

Map<String, dynamic> sessionJson({
  String accessToken = 'access-1',
  String role = 'TECHNICIAN',
}) => {
  'accessToken': accessToken,
  'user': {
    'id': 'u1',
    'email': 'a@b.uy',
    'fullName': 'Ana Pérez',
    'isPlatformAdmin': false,
  },
  'workshop': {'id': 'w1', 'name': 'Taller Uno', 'status': 'ACTIVE'},
  'role': role,
};

Map<String, dynamic> meJson({
  String role = 'TECHNICIAN',
  List<String>? permissions,
  Map<String, String>? modules,
}) => {
  'user': {
    'id': 'u1',
    'email': 'a@b.uy',
    'fullName': 'Ana Pérez',
    'isPlatformAdmin': false,
    'phone': null,
  },
  'workshop': {'id': 'w1', 'name': 'Taller Uno', 'status': 'ACTIVE'},
  'role': role,
  'permissions': permissions ?? ['work_orders.read', 'evidence.upload'],
  'modules': ?modules,
};

SessionGrant grant({
  String access = 'access-1',
  String refresh = 'refresh-1',
}) => SessionGrant(
  session: sessionDataFromJson(sessionJson(accessToken: access)),
  refreshToken: refresh,
);

/// API de autenticación falsa con respuestas programables.
class FakeAuthRepository implements AuthRepository {
  Future<LoginResult> Function(String email, String password)? onLogin;
  Future<SessionGrant> Function(String refreshToken)? onRefresh;
  Future<SessionGrant> Function(String selectionToken, String workshopId)?
  onSelect;
  Future<MeData> Function(String accessToken)? onMe;
  Future<void> Function(String refreshToken)? onLogout;
  int refreshCalls = 0;
  int logoutCalls = 0;

  @override
  Future<LoginResult> login(String email, String password) =>
      onLogin!(email, password);

  @override
  Future<SessionGrant> refresh(String refreshToken) {
    refreshCalls++;
    return onRefresh!(refreshToken);
  }

  @override
  Future<SessionGrant> selectWorkshop(
    String selectionToken,
    String workshopId,
  ) => onSelect!(selectionToken, workshopId);

  @override
  Future<SessionGrant> switchWorkshop({
    required String workshopId,
    required String accessToken,
    required String refreshToken,
  }) async => grant(access: 'access-switched', refresh: 'refresh-switched');

  @override
  Future<void> logout(String refreshToken) {
    logoutCalls++;
    return onLogout == null ? Future.value() : onLogout!(refreshToken);
  }

  @override
  Future<MeData> me(String accessToken) => onMe == null
      ? Future.value(meDataFromJson(meJson()))
      : onMe!(accessToken);

  @override
  Future<List<WorkshopChoice>> workshops(String accessToken) async => const [];
}

ApiException status(int s, [String? code]) =>
    ApiException(status: s, code: code);

/// Permisos reales del rol TECHNICIAN (medidos contra el backend local).
const technicianPermissions = [
  'appointments.read',
  'customers.read',
  'documents.read',
  'evidence.delete',
  'evidence.read',
  'evidence.update',
  'evidence.upload',
  'maintenance.read',
  'maintenance.write',
  'notifications.read',
  'reception.read',
  'search.read',
  'vehicles.mileage_create',
  'vehicles.read',
  'work_orders.change_status',
  'work_orders.edit_items',
  'work_orders.read',
  'work_orders.update',
  'workshop.read',
];
