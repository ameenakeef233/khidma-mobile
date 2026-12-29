import 'campus_service.dart';
import 'app_mode_service.dart';
import 'social_service.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/transport_booking.dart';

class BookingService {
  BookingService({SupabaseClient? client, CampusService? updates})
    : _client = client ?? Supabase.instance.client,
      _updates =
          updates ?? CampusService(client: client ?? Supabase.instance.client);

  final SupabaseClient _client;
  final CampusService _updates;
  String? get currentUserId => _client.auth.currentUser?.id;

  Future<String> createBooking({
    required String pickupName,
    required double pickupLat,
    required double pickupLng,
    required String destinationName,
    String? destinationRemark,
    required double destinationLat,
    required double destinationLng,
    required double distanceKm,
    required double fare,
    required DateTime scheduledAt,
  }) async {
    if (AppModeService.modeFor(_client) == AppMode.driver) {
      throw const BookingException(AppModeService.normalMessage);
    }
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const BookingException('Please log in again.');
    }
    if ((destinationRemark?.trim().length ?? 0) > 300) {
      throw const BookingException(
        'Keep the destination remark within 300 characters.',
      );
    }
    try {
      final response = await _client
          .from('transport_bookings')
          .insert({
            'rider_id': userId,
            'pickup_name': pickupName,
            'pickup_lat': pickupLat,
            'pickup_lng': pickupLng,
            'destination_name': destinationName,
            if (destinationRemark?.trim().isNotEmpty == true)
              'destination_remark': destinationRemark!.trim(),
            'destination_lat': destinationLat,
            'destination_lng': destinationLng,
            'distance_km': distanceKm,
            'fare': fare,
            'scheduled_at': scheduledAt.toIso8601String(),
            'status': 'finding_driver',
          })
          .select('id')
          .single();
      return response['id'] as String;
    } on PostgrestException catch (error) {
      throw BookingException(error.message);
    }
  }

  Stream<TransportBooking?> watchBooking(String bookingId) =>
      _updates.watch(() async {
        final row = await _client
            .from('transport_bookings')
            .select()
            .eq('id', bookingId)
            .maybeSingle();
        return row == null ? null : TransportBooking.fromMap(row);
      });

  Stream<List<TransportBooking>> watchAvailableBookings() {
    final userId = currentUserId;
    return _updates.watch(() async {
      final rows = await _client
          .from('transport_bookings')
          .select()
          .eq('status', 'finding_driver')
          .isFilter('driver_id', null)
          .neq('rider_id', userId ?? '')
          .order('created_at');
      final ranks = CampusService.enabled
          ? await SocialService(
              client: _client,
            ).ranks(rows.map((r) => r['rider_id'] as String), role: 'passenger')
          : <String, dynamic>{};
      final bookings = rows
          .map(
            (r) => TransportBooking.fromMap({
              ...r,
              'rider_reputation': ranks[r['rider_id']],
            }),
          )
          .toList();
      if (CampusService.enabled)
        bookings.sort(
          (a, b) => compareReputation(a.riderReputation, b.riderReputation),
        );
      return bookings;
    });
  }

  Future<void> acceptBooking(String bookingId, {String? vehicleId}) async {
    if (AppModeService.modeFor(_client) == AppMode.normal) {
      throw const BookingException(AppModeService.driverMessage);
    }
    final driverId = _client.auth.currentUser?.id;
    if (driverId == null) {
      throw const BookingException('Please log in again.');
    }
    try {
      final result = await _client
          .from('transport_bookings')
          .update({
            'driver_id': driverId,
            'status': 'accepted',
            'vehicle_selection_id': ?vehicleId,
          })
          .eq('id', bookingId)
          .eq('status', 'finding_driver')
          .neq('rider_id', driverId)
          .select();
      if (result.isEmpty) {
        throw const BookingException(
          'You cannot accept your own booking, or this job is no longer available.',
        );
      }
    } on PostgrestException catch (error) {
      if (error.code == 'P0001') throw BookingException(error.message);
      rethrow;
    }
  }

  Stream<List<TransportBooking>> watchMyBookingsAsRider() {
    final userId = _client.auth.currentUser?.id;
    return _updates.watch(() async {
      final rows = await _client
          .from('transport_bookings')
          .select()
          .eq('rider_id', userId ?? '')
          .order('created_at', ascending: false);
      return rows.map(TransportBooking.fromMap).toList();
    });
  }

  Stream<List<TransportBooking>> watchMyAcceptedJobs() {
    final userId = _client.auth.currentUser?.id;
    return _updates.watch(() async {
      final rows = await _client
          .from('transport_bookings')
          .select()
          .eq('driver_id', userId ?? '')
          .order('created_at', ascending: false);
      return rows.map(TransportBooking.fromMap).toList();
    });
  }

  Future<void> markAsPaid(String bookingId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw const BookingException('Please log in again.');
    }
    try {
      final changed = await _client
          .from('transport_bookings')
          .update({'payment_status': 'paid', 'payment_method': 'cash'})
          .eq('id', bookingId)
          .eq('driver_id', uid)
          .eq('payment_status', 'unpaid')
          .inFilter('status', ['accepted', 'in_progress', 'completed'])
          .select('id');
      if (changed.isEmpty) {
        throw const BookingException(
          'This booking is not eligible for cash payment confirmation.',
        );
      }
    } on PostgrestException catch (error) {
      throw BookingException(error.message);
    }
  }

  Future<void> cancelBooking(String bookingId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw const BookingException('Please log in again.');
    }
    try {
      final res = await _client
          .from('transport_bookings')
          .update({'status': 'cancelled'})
          .eq('id', bookingId)
          .or('rider_id.eq.$uid,driver_id.eq.$uid')
          .inFilter('status', ['finding_driver', 'accepted'])
          .neq('pickup_phase', 'picked_up')
          .select();
      if (res.isEmpty) {
        throw const BookingException(
          'This booking can no longer be cancelled.',
        );
      }
    } on PostgrestException catch (e) {
      throw BookingException(e.message);
    }
  }

  Future<void> headToPickup(String bookingId) =>
      _pickupStep(bookingId, from: 'assigned', to: 'heading_to_pickup');

  Future<void> confirmPickup(String bookingId) =>
      _pickupStep(bookingId, from: 'heading_to_pickup', to: 'picked_up');

  Future<void> _pickupStep(
    String bookingId, {
    required String from,
    required String to,
  }) async {
    if (AppModeService.modeFor(_client) == AppMode.normal) {
      throw const BookingException(AppModeService.driverMessage);
    }
    final uid = currentUserId;
    if (uid == null) throw const BookingException('Please log in again.');
    try {
      final changed = await _client
          .from('transport_bookings')
          .update({'pickup_phase': to})
          .eq('id', bookingId)
          .eq('driver_id', uid)
          .eq('status', 'accepted')
          .eq('pickup_phase', from)
          .select('id');
      if (changed.isEmpty) {
        throw const BookingException(
          'Trip has changed. Refresh and try again.',
        );
      }
    } on PostgrestException catch (e) {
      throw BookingException(e.message);
    }
  }

  Future<void> startTrip(String bookingId) => _advance(
    bookingId,
    from: 'accepted',
    to: 'in_progress',
    error: 'Confirm pickup before heading to the destination.',
    pickupPhase: 'picked_up',
  );

  Future<void> completeTrip(String bookingId) => _advance(
    bookingId,
    from: 'in_progress',
    to: 'completed',
    error: 'Unable to complete trip.',
  );

  Future<void> _advance(
    String bookingId, {
    required String from,
    required String to,
    required String error,
    String? pickupPhase,
  }) async {
    if (AppModeService.modeFor(_client) == AppMode.normal) {
      throw const BookingException(AppModeService.driverMessage);
    }
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw const BookingException('Please log in again.');
    }
    try {
      var query = _client
          .from('transport_bookings')
          .update({'status': to})
          .eq('id', bookingId)
          .eq('driver_id', uid)
          .eq('status', from);
      if (pickupPhase != null) query = query.eq('pickup_phase', pickupPhase);
      final res = await query.select();
      if (res.isEmpty) throw BookingException(error);
    } on PostgrestException catch (e) {
      throw BookingException(e.message);
    }
  }
}

class BookingException implements Exception {
  const BookingException(this.message);
  final String message;
}
