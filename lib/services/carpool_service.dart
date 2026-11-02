import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/carpool_booking.dart';
import '../models/carpool_ride.dart';

class CarpoolService {
  CarpoolService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<void> createRide({
    required String pickupName,
    required double pickupLat,
    required double pickupLng,
    required String destinationName,
    required double destinationLat,
    required double destinationLng,
    required DateTime departureAt,
    required int totalSeats,
    required double pricePerSeat,
    String? notes,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const CarpoolException('Sila log masuk semula.');
    }
    try {
      await _client.from('carpool_rides').insert({
        'driver_id': userId,
        'pickup_name': pickupName,
        'pickup_lat': pickupLat,
        'pickup_lng': pickupLng,
        'destination_name': destinationName,
        'destination_lat': destinationLat,
        'destination_lng': destinationLng,
        'departure_at': departureAt.toUtc().toIso8601String(),
        'total_seats': totalSeats,
        'seats_remaining': totalSeats,
        'price_per_seat': pricePerSeat,
        'notes': notes,
      });
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Stream<List<CarpoolRide>> watchAvailableRides() {
    return _client
        .from('carpool_rides')
        .stream(primaryKey: ['id'])
        .eq('status', 'open')
        .order('departure_at')
        .map((rows) => rows.map(CarpoolRide.fromMap).toList());
  }

  Stream<List<CarpoolRide>> watchMyRidesAsDriver() {
    final userId = _client.auth.currentUser?.id;
    return _client
        .from('carpool_rides')
        .stream(primaryKey: ['id'])
        .eq('driver_id', userId ?? '')
        .order('created_at', ascending: false)
        .map((rows) => rows.map(CarpoolRide.fromMap).toList());
  }

  Stream<CarpoolRide?> watchRide(String rideId) {
    return _client
        .from('carpool_rides')
        .stream(primaryKey: ['id'])
        .eq('id', rideId)
        .map((rows) => rows.isEmpty ? null : CarpoolRide.fromMap(rows.first));
  }

  Stream<List<CarpoolBooking>> watchBookingsForRide(String rideId) {
    return _client
        .from('carpool_bookings')
        .stream(primaryKey: ['id'])
        .eq('ride_id', rideId)
        .order('created_at')
        .map((rows) => rows.map(CarpoolBooking.fromMap).toList());
  }

  Stream<CarpoolBooking?> watchMyBookingForRide(String rideId) {
    final userId = _client.auth.currentUser?.id;
    return _client
        .from('carpool_bookings')
        .stream(primaryKey: ['id'])
        .eq('ride_id', rideId)
        .map((rows) {
          final mine = rows.where((r) => r['rider_id'] == userId);
          return mine.isEmpty ? null : CarpoolBooking.fromMap(mine.first);
        });
  }

  Future<void> cancelRide(String rideId) async {
    try {
      await _client
          .from('carpool_rides')
          .update({'status': 'cancelled'})
          .eq('id', rideId);
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Future<void> updateRide({
    required String rideId,
    required String pickupName,
    required double pickupLat,
    required double pickupLng,
    required String destinationName,
    required double destinationLat,
    required double destinationLng,
    required DateTime departureAt,
    required int totalSeats,
    required double pricePerSeat,
    String? notes,
  }) async {
    try {
      await _client
          .from('carpool_rides')
          .update({
            'pickup_name': pickupName,
            'pickup_lat': pickupLat,
            'pickup_lng': pickupLng,
            'destination_name': destinationName,
            'destination_lat': destinationLat,
            'destination_lng': destinationLng,
            'departure_at': departureAt.toUtc().toIso8601String(),
            'total_seats': totalSeats,
            'price_per_seat': pricePerSeat,
            'notes': notes,
          })
          .eq('id', rideId);
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Future<void> requestBooking({
    required String rideId,
    required int seats,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const CarpoolException('Sila log masuk semula.');
    }
    try {
      await _client.from('carpool_bookings').insert({
        'ride_id': rideId,
        'rider_id': userId,
        'seats_requested': seats,
      });
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Future<void> acceptBooking(CarpoolBooking booking) async {
    try {
      await _client
          .from('carpool_bookings')
          .update({'status': 'accepted'})
          .eq('id', booking.id);

      final ride = await _client
          .from('carpool_rides')
          .select('seats_remaining')
          .eq('id', booking.rideId)
          .single();
      final currentRemaining = ride['seats_remaining'] as int;
      final newRemaining = (currentRemaining - booking.seatsRequested).clamp(
        0,
        currentRemaining,
      );

      await _client
          .from('carpool_rides')
          .update({
            'seats_remaining': newRemaining,
            if (newRemaining == 0) 'status': 'full',
          })
          .eq('id', booking.rideId);
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Future<void> rejectBooking(String bookingId) async {
    try {
      await _client
          .from('carpool_bookings')
          .update({'status': 'rejected'})
          .eq('id', bookingId);
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Stream<List<CarpoolBooking>> watchPendingRequestsForMyRides() {
    return _client
        .from('carpool_bookings')
        .stream(primaryKey: ['id'])
        .eq('status', 'pending')
        .order('created_at')
        .map((rows) => rows.map(CarpoolBooking.fromMap).toList());
  }

  Stream<List<CarpoolBooking>> watchMyBookingsAsRider() {
    final userId = _client.auth.currentUser?.id;
    return _client
        .from('carpool_bookings')
        .stream(primaryKey: ['id'])
        .eq('rider_id', userId ?? '')
        .order('created_at', ascending: false)
        .map((rows) => rows.map(CarpoolBooking.fromMap).toList());
  }

  Future<CarpoolRide?> getRide(String rideId) async {
    try {
      final row = await _client
          .from('carpool_rides')
          .select()
          .eq('id', rideId)
          .single();
      return CarpoolRide.fromMap(row);
    } catch (_) {
      return null;
    }
  }

  Future<void> cancelBooking(String bookingId) async {
    try {
      await _client
          .from('carpool_bookings')
          .update({'status': 'cancelled'})
          .eq('id', bookingId);
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Future<void> markBookingAsPaid(String bookingId) async {
    try {
      await _client
          .from('carpool_bookings')
          .update({'payment_status': 'paid'})
          .eq('id', bookingId);
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }
}

class CarpoolException implements Exception {
  const CarpoolException(this.message);
  final String message;
}
