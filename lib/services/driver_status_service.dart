import 'app_mode_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DriverStatusService {
  DriverStatusService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<int> getActiveDriverCount() async {
    final rows = await _client
        .from('profiles')
        .select('id')
        .eq('role', 2)
        .eq('is_active', true);
    return (rows as List).length;
  }

  Stream<int> watchActiveDriverCount() {
    return _client
        .from('profiles')
        .stream(primaryKey: ['id'])
        .eq('role', 2)
        .map((rows) => rows.where((r) => r['is_active'] == true).length);
  }

  Future<bool> getMyActiveStatus() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return false;
    final response = await _client
        .from('profiles')
        .select('is_active')
        .eq('id', userId)
        .single();
    return response['is_active'] as bool? ?? false;
  }

  Future<void> setActive(bool isActive) async {
    if (isActive && AppModeService.modeFor(_client) != AppMode.driver) {
      throw const DriverStatusException(AppModeService.driverMessage);
    }
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client
        .from('profiles')
        .update({'is_active': isActive})
        .eq('id', userId);
  }

  static bool validLocation(double lat, double lng) =>
      lat.isFinite && lng.isFinite && lat >= -90 && lat <= 90 &&
      lng >= -180 && lng <= 180;

  Future<void> updateMyLocation(double lat, double lng) async {
    if (!validLocation(lat, lng)) return;
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await _client
          .from('profiles')
          .update({'current_lat': lat, 'current_lng': lng})
          .eq('id', userId);
    } catch (_) {}
  }

  Stream<Map<String, double>?> watchDriverLocation(String driverId) {
    return _client
        .from('profiles')
        .stream(primaryKey: ['id'])
        .eq('id', driverId)
        .map((rows) {
          if (rows.isEmpty) return null;
          final lat = rows.first['current_lat'] as num?;
          final lng = rows.first['current_lng'] as num?;
          if (lat == null || lng == null ||
              !validLocation(lat.toDouble(), lng.toDouble())) {
            return null;
          }
          return {'lat': lat.toDouble(), 'lng': lng.toDouble()};
        });
  }

  Future<Map<String, dynamic>?> getMyApplication() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    try {
      return await _client
          .from('driver_applications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
    } catch (_) {
      return null;
    }
  }

  Future<void> updateApplication({
    required String vehicleModel,
    required String plateNumber,
    required String phoneNumber,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client
        .from('driver_applications')
        .update({
          'vehicle_model': vehicleModel,
          'plate_number': plateNumber,
          'phone_number': phoneNumber,
        })
        .eq('user_id', userId);
  }

  Future<void> deactivateDriverRole() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client
        .from('profiles')
        .update({'role': 1, 'is_active': false})
        .eq('id', userId);
  }

  Future<void> submitDriverApplication({
    required String vehicleModel,
    required String plateNumber,
    required String phoneNumber,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const DriverStatusException('Please log in again.');
    }
    try {
      await _client.from('driver_applications').insert({
        'user_id': userId,
        'vehicle_model': vehicleModel,
        'plate_number': plateNumber,
        'phone_number': phoneNumber,
      });
      // Role TIDAK auto-update lagi — tunggu admin approve dalam admin panel
    } on PostgrestException catch (error) {
      throw DriverStatusException(error.message);
    }
  }
}

class DriverStatusException implements Exception {
  const DriverStatusException(this.message);
  final String message;
}
