import 'package:gestiontm_mobile/features/auth/domain/entities/auth_entities.dart';
import 'package:gestiontm_mobile/features/customers/domain/entities/customer_entities.dart';
import 'package:gestiontm_mobile/features/vehicles/domain/entities/vehicle_entities.dart';
import 'package:gestiontm_mobile/domain/cursor_page.dart';
import 'package:gestiontm_mobile/features/workshop/domain/entities/member.dart';
import 'package:gestiontm_mobile/features/customers/domain/repositories/customers_repository.dart';
import 'package:gestiontm_mobile/features/vehicles/domain/repositories/vehicles_repository.dart';
import 'package:gestiontm_mobile/features/workshop/domain/repositories/members_repository.dart';

class FakeCustomersRepository implements CustomersRepository {
  FakeCustomersRepository([List<Customer>? initial])
    : customers = initial ?? [];

  final List<Customer> customers;
  final List<Map<String, Object?>> creates = [];
  final List<String?> searches = [];
  Object? nextCreateError;
  int _n = 0;

  @override
  Future<CursorPage<Customer>> list({
    String? q,
    String? cursor,
    int limit = 8,
  }) async {
    searches.add(q);
    final needle = q?.trim().toLowerCase();
    final rows = customers
        .where(
          (c) =>
              needle == null ||
              needle.isEmpty ||
              c.fullName.toLowerCase().contains(needle),
        )
        .take(limit)
        .toList();
    return CursorPage(items: rows, nextCursor: null);
  }

  @override
  Future<Customer> get(String id) async =>
      customers.firstWhere((c) => c.id == id);

  @override
  Future<Customer> create({
    required String fullName,
    required String? phone,
  }) async {
    creates.add({'fullName': fullName, 'phone': phone});
    final e = nextCreateError;
    if (e != null) {
      nextCreateError = null;
      throw e;
    }
    final c = Customer(
      id: 'cust-${++_n}',
      fullName: fullName.trim(),
      phone: phone,
    );
    customers.add(c);
    return c;
  }
}

class FakeVehiclesRepository implements VehiclesRepository {
  FakeVehiclesRepository([List<Vehicle>? initial]) : vehicles = initial ?? [];

  final List<Vehicle> vehicles;
  final List<String> lookups = [];
  final List<Map<String, Object?>> creates = [];
  Object? nextCreateError;
  Object? lookupError;
  Map<String, int?> mileage = {};
  int _n = 0;

  @override
  Future<Vehicle?> findByPlate(String plate) async {
    lookups.add(plate);
    if (lookupError != null) throw lookupError!;
    for (final v in vehicles) {
      if (v.plate == plate) return v;
    }
    return null;
  }

  @override
  Future<Vehicle> create({
    required String customerId,
    required String plate,
    String? brand,
    String? model,
    int? year,
  }) async {
    creates.add({
      'customerId': customerId,
      'plate': plate,
      'brand': brand,
      'model': model,
      'year': year,
    });
    final e = nextCreateError;
    if (e != null) {
      nextCreateError = null;
      throw e;
    }
    final v = Vehicle(
      id: 'veh-${++_n}',
      customerId: customerId,
      ownerName: 'Dueño',
      plate: plate,
      brand: brand?.isEmpty ?? true ? null : brand,
      model: model?.isEmpty ?? true ? null : model,
      year: year,
    );
    vehicles.add(v);
    return v;
  }

  @override
  Future<int?> lastMileage(String vehicleId) async => mileage[vehicleId];

  final List<MileageReading> readingList = [];
  final List<int> addedReadings = [];
  Object? readingError;
  bool nextReadingDecreased = false;

  @override
  Future<Vehicle> get(String id) async =>
      vehicles.firstWhere((v) => v.id == id);

  @override
  Future<List<Vehicle>> byCustomer(String customerId) async =>
      vehicles.where((v) => v.customerId == customerId).toList();

  @override
  Future<List<MileageReading>> readings(
    String vehicleId, {
    int limit = 10,
  }) async => readingList;

  @override
  Future<MileageResult> addReading(String vehicleId, int value) async {
    if (readingError != null) throw readingError!;
    addedReadings.add(value);
    final r = MileageReading(
      id: 'r${addedReadings.length}',
      value: value,
      readAt: '2026-12-05T15:00:00.000Z',
      source: 'WORKSHOP_MANUAL',
    );
    readingList.insert(0, r);
    return MileageResult(reading: r, decreased: nextReadingDecreased);
  }
}

class FakeMembersRepository implements MembersRepository {
  FakeMembersRepository([List<Member>? members])
    : members = members ?? const [];

  final List<Member> members;

  @override
  Future<List<Member>> activeMembers() async => members;
}

const sampleMembers = [
  Member(
    membershipId: 'm-ana',
    fullName: 'Ana Pérez',
    role: MembershipRole.technician,
  ),
  Member(
    membershipId: 'm-beto',
    fullName: 'Beto Díaz',
    role: MembershipRole.technician,
  ),
];
