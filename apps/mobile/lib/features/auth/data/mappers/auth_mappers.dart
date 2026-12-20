import '../../domain/entities/auth_entities.dart';

AuthUser authUserFromJson(Map<String, dynamic> json) => AuthUser(
  id: json['id'] as String,
  email: json['email'] as String?,
  username: json['username'] as String?,
  mustChangePassword: json['mustChangePassword'] as bool? ?? false,
  fullName: json['fullName'] as String,
  isPlatformAdmin: json['isPlatformAdmin'] as bool? ?? false,
  phone: json['phone'] as String?,
);

AuthWorkshop authWorkshopFromJson(Map<String, dynamic> json) => AuthWorkshop(
  id: json['id'] as String,
  name: json['name'] as String,
  status: json['status'] as String,
);

WorkshopChoice workshopChoiceFromJson(Map<String, dynamic> json) =>
    WorkshopChoice(
      membershipId: json['membershipId'] as String,
      workshopId: json['workshopId'] as String,
      workshopName: json['workshopName'] as String,
      workshopStatus: json['workshopStatus'] as String,
      role:
          MembershipRole.tryParse(json['role'] as String?) ??
          MembershipRole.technician,
    );

SessionData sessionDataFromJson(Map<String, dynamic> json) => SessionData(
  accessToken: json['accessToken'] as String,
  user: authUserFromJson(json['user'] as Map<String, dynamic>),
  workshop: json['workshop'] == null
      ? null
      : authWorkshopFromJson(json['workshop'] as Map<String, dynamic>),
  role: MembershipRole.tryParse(json['role'] as String?),
);

MeData meDataFromJson(Map<String, dynamic> json) => MeData(
  user: authUserFromJson(json['user'] as Map<String, dynamic>),
  workshop: json['workshop'] == null
      ? null
      : authWorkshopFromJson(json['workshop'] as Map<String, dynamic>),
  role: MembershipRole.tryParse(json['role'] as String?),
  permissions: {
    for (final p in (json['permissions'] as List? ?? const [])) p as String,
  },
  modules: {
    for (final e
        in (json['modules'] as Map<String, dynamic>? ?? const {}).entries)
      e.key: e.value as String,
  },
);
