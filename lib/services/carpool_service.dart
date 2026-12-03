import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/carpool_booking.dart';
import 'available_carpool_rides.dart';
import '../models/carpool_ride.dart';

class CarpoolService {
  CarpoolService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<String> createRide({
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
      throw const CarpoolException('Please log in again.');
    }
    try {
      final created = await _client
          .from('carpool_rides')
          .insert({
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
          })
          .select('id')
          .single();
      return created['id'] as String;
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Stream<List<CarpoolRide>> watchAvailableRides() {
    return availableCarpoolRides(
      _client
          .from('carpool_rides')
          .stream(primaryKey: ['id'])
          .order('departure_at')
          .map((rows) => rows.map(CarpoolRide.fromMap).toList()),
      excludeDriverId: _client.auth.currentUser?.id,
    );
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

  Future<void> startRide(String rideId) =>
      _transition('start_carpool_ride', rideId);

  Future<void> completeRide(String rideId) =>
      _transition('complete_carpool_ride', rideId);

  Future<void> _transition(String rpc, String rideId) async {
    if (_client.auth.currentUser == null) {
      throw const CarpoolException('Please log in again.');
    }
    try {
      await _client.rpc(rpc, params: {'p_ride_id': rideId});
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Future<void> cancelRide(String rideId) async {
    try {
      final changed = await _client
          .from('carpool_rides')
          .update({'status': 'cancelled'})
          .eq('id', rideId)
          .eq('driver_id', _client.auth.currentUser?.id ?? '')
          .eq('status', 'open')
          .select('id');
      if (changed.isEmpty) {
        throw const CarpoolException(
          'Ride is no longer available for editing or cancellation.',
        );
      }
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Future<void> updateRide({
    required String rideId,
    required int expectedTotalSeats,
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
      final changed = await _client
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
            'seats_remaining': totalSeats,
            'price_per_seat': pricePerSeat,
            'notes': notes,
          })
          .eq('id', rideId)
          .eq('driver_id', _client.auth.currentUser?.id ?? '')
          .eq('status', 'open')
          .eq('total_seats', expectedTotalSeats)
          .eq('seats_remaining', expectedTotalSeats)
          .select('id');
      if (changed.isEmpty) {
        throw const CarpoolException(
          'Ride availability changed. Reopen the ride to edit its latest details.',
        );
      }
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Future<void> updateRideNotes(String rideId, String? notes) async {
    try {
      final changed = await _client
          .from('carpool_rides')
          .update({'notes': notes})
          .eq('id', rideId)
          .eq('driver_id', _client.auth.currentUser?.id ?? '')
          .inFilter('status', ['open', 'full'])
          .select('id');
      if (changed.isEmpty) {
        throw const CarpoolException('This ride can no longer be edited.');
      }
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
      throw const CarpoolException('Please sign in again.');
    }
    try {
      await _client.rpc(
        'join_carpool_ride',
        params: {'p_ride_id': rideId, 'p_seats': seats},
      );
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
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
      await _client.rpc(
        'leave_carpool_ride',
        params: {'p_booking_id': bookingId},
      );
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Future<void> markBookingAsPaid(String bookingId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw const CarpoolException('Please log in again.');
    }
    try {
      final changed = await _client
          .from('carpool_bookings')
          .update({'payment_status': 'paid'})
          .eq('id', bookingId)
          .eq('rider_id', uid)
          .eq('payment_status', 'unpaid')
          .inFilter('status', ['accepted', 'completed'])
          .select('id');
      if (changed.isEmpty) {
        throw const CarpoolException(
          'This booking is not eligible for payment confirmation.',
        );
      }
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }
}

class CarpoolException implements Exception {
  const CarpoolException(this.message);
  final String message;
}
