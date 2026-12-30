import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_mode_service.dart';
import 'campus_service.dart';

class DriverStatusService {
  DriverStatusService({SupabaseClient? client, CampusService? updates})
    : _client = client ?? Supabase.instance.client,
      _updates =
          updates ?? CampusService(client: client ?? Supabase.instance.client);

  final SupabaseClient _client;
  final CampusService _updates;
  static final _statusByClient =
      Expando<ValueNotifier<({String userId, bool online})?>>();

  ValueNotifier<({String userId, bool online})?> get _status =>
      _statusByClient[_client] ??= ValueNotifier(null);

  ValueListenable<({String userId, bool online})?> get activeStatusChanges =>
      _status;

  Future<int> getActiveDriverCount() async {
    final rows = await _client
        .from('profile_directory')
        .select('id')
        .eq('role', 2)
        .eq('is_active', true);
    return (rows as List).length;
  }

  Stream<int> watchActiveDriverCount() {
    return CampusService(client: _client).watch(getActiveDriverCount);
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
    if (_client.auth.currentUser?.id == userId) {
      _status.value = (userId: userId, online: isActive);
    }
  }

  static bool validLocation(double lat, double lng) =>
      lat.isFinite &&
      lng.isFinite &&
      lat >= -90 &&
      lat <= 90 &&
      lng >= -180 &&
      lng <= 180;

  Future<void> updateMyLocation(double lat, double lng) async {
    if (!validLocation(lat, lng)) return;
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await _client
          .from('profiles')
          .update({'current_lat': lat, 'current_lng': lng})
          .eq('id', userId);
      if (_client.auth.currentUser?.id == userId) {
        // RLS may now allow jobs that were hidden by the stale-location check.
        _updates.notifyChanges();
      }
    } catch (_) {}
  }

  Stream<Map<String, double>?> watchDriverLocation(String driverId) {
    return CampusService(client: _client).watch(() async {
      final data = await _client.rpc(
        'driver_location',
        params: {'p_driver': driverId},
      );
      if (data == null) return null;
      final row = Map<String, dynamic>.from(data as Map);
      final lat = row['lat'] as num?;
      final lng = row['lng'] as num?;
      if (lat == null ||
          lng == null ||
          !validLocation(lat.toDouble(), lng.toDouble()))
        return null;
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
    await _client.rpc('deactivate_driver_role');
  }
}

class DriverStatusException implements Exception {
  const DriverStatusException(this.message);
  final String message;
}
