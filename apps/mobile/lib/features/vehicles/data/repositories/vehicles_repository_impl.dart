import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../domain/entities/vehicle_entities.dart';
import '../mappers/vehicle_mappers.dart';
import '../../domain/repositories/vehicles_repository.dart';

class DioVehiclesRepository implements VehiclesRepository {
  DioVehiclesRepository(this._dio);

  final Dio _dio;

  @override
  Future<Vehicle?> findByPlate(String plate) async {
    final json = await _call(
      () => _dio.get<Map<String, dynamic>>(
        '/vehicles',
        queryParameters: {'plate': plate, 'limit': 5},
      ),
    );
    final items = json['items'] as List;
    return items.isEmpty
        ? null
        : vehicleFromJson(items.first as Map<String, dynamic>);
  }

  @override
  Future<Vehicle> create({
    required String customerId,
    required String plate,
    String? brand,
    String? model,
    int? year,
  }) async => vehicleFromJson(
    await _call(
      () => _dio.post<Map<String, dynamic>>(
        '/vehicles',
        data: {
          'customerId': customerId,
          'plate': plate,
          if (brand != null && brand.trim().isNotEmpty) 'brand': brand.trim(),
          if (model != null && model.trim().isNotEmpty) 'model': model.trim(),
          'year': ?year,
        },
      ),
    ),
  );

  @override
  Future<int?> lastMileage(String vehicleId) async {
    final json = await _call(
      () => _dio.get<Map<String, dynamic>>(
        '/vehicles/$vehicleId/mileage-readings',
        queryParameters: {'limit': 1},
      ),
    );
    final items = json['items'] as List;
    return items.isEmpty
        ? null
        : (items.first as Map<String, dynamic>)['value'] as int;
  }

  @override
  Future<Vehicle> get(String id) async => vehicleFromJson(
    await _call(() => _dio.get<Map<String, dynamic>>('/vehicles/$id')),
  );

  @override
  Future<List<Vehicle>> byCustomer(String customerId) async {
    final json = await _call(
      () => _dio.get<Map<String, dynamic>>(
        '/vehicles',
        queryParameters: {'customerId': customerId, 'limit': 50},
      ),
    );
    return [
      for (final v in json['items'] as List)
        vehicleFromJson(v as Map<String, dynamic>),
    ];
  }

  @override
  Future<List<MileageReading>> readings(
    String vehicleId, {
    int limit = 10,
  }) async {
    final json = await _call(
      () => _dio.get<Map<String, dynamic>>(
        '/vehicles/$vehicleId/mileage-readings',
        queryParameters: {'limit': limit},
      ),
    );
    return [
      for (final r in json['items'] as List)
        mileageReadingFromJson(r as Map<String, dynamic>),
    ];
  }

  @override
  Future<MileageResult> addReading(String vehicleId, int value) async {
    final json = await _call(
      () => _dio.post<Map<String, dynamic>>(
        '/vehicles/$vehicleId/mileage-readings',
        data: {'value': value},
      ),
    );
    return MileageResult(
      reading: mileageReadingFromJson(json),
      decreased: json['warning'] == 'MILEAGE_DECREASED',
    );
  }

  Future<Map<String, dynamic>> _call(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) async {
    try {
      return (await request()).data!;
    } catch (e) {
      throw mapDioError(e);
    }
  }
}
