import 'app_mode_service.dart';
import 'campus_service.dart';
import 'social_service.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/carpool_booking.dart';
import 'available_carpool_rides.dart';
import '../models/carpool_ride.dart';

class CarpoolService {
  CarpoolService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  String? get currentUserId => _client.auth.currentUser?.id;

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
    String? radarPickupPlaceId,
    bool? radarDestinationPublic,
    String? vehicleId,
  }) async {
    if (AppModeService.modeFor(_client) == AppMode.normal) {
      throw const CarpoolException(AppModeService.driverMessage);
    }
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const CarpoolException('Please log in again.');
    }
    if ((radarPickupPlaceId != null || radarDestinationPublic == true) &&
        !departureAt.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
      throw const CarpoolException(
        'Set departure at least five minutes ahead for Live Radar.',
      );
    }
    try {
      final created = await _client
          .from('carpool_rides')
          .insert({
            'driver_id': userId,
            'vehicle_selection_id': ?vehicleId,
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
            'radar_pickup_place_id': ?radarPickupPlaceId,
            'radar_destination_public': ?radarDestinationPublic,
          })
          .select('id')
          .single();
      return created['id'] as String;
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }

  Stream<List<CarpoolRide>> watchAvailableRides() {
    if (CampusService.enabled) {
      final social = SocialService(client: _client);
      return availableCarpoolRides(
        CampusService(client: _client).watch(() async {
          final rows = await _client
              .from('carpool_rides')
              .select()
              .eq('status', 'open')
              .gt('seats_remaining', 0)
              .order('departure_at');
          final ranks = await social.ranks(
            rows.map((r) => r['driver_id'] as String),
            role: 'driver',
          );
          final rides = rows
              .map(
                (r) => CarpoolRide.fromMap({
                  ...r,
                  'driver_reputation': ranks[r['driver_id']],
                }),
              )
              .toList();
          rides.sort((a, b) {
            final reputation = compareReputation(
              a.driverReputation,
              b.driverReputation,
            );
            return reputation != 0
                ? reputation
                : a.departureAt.compareTo(b.departureAt);
          });
          return rides;
        }),
        excludeDriverId: _client.auth.currentUser?.id,
      );
    }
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
    return CampusService(client: _client).watch(() async {
      final rows = await _client
          .from('carpool_rides')
          .select()
          .eq('driver_id', userId ?? '')
          .order('created_at', ascending: false);
      return rows.map(CarpoolRide.fromMap).toList();
    });
  }

  Stream<CarpoolRide?> watchRide(String rideId) {
    // Reuse authenticated, serialized reads with realtime invalidation and the
    // existing polling fallback when a realtime transport is unavailable.
    return CampusService(client: _client).watch(() async {
      final row = await _client
          .from('carpool_rides')
          .select()
          .eq('id', rideId)
          .maybeSingle();
      return row == null ? null : CarpoolRide.fromMap(row);
    });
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
    if (AppModeService.modeFor(_client) == AppMode.normal) {
      throw const CarpoolException(AppModeService.driverMessage);
    }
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
    String? radarPickupPlaceId,
    bool? radarDestinationPublic,
  }) async {
    if (AppModeService.modeFor(_client) == AppMode.normal) {
      throw const CarpoolException(AppModeService.driverMessage);
    }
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
            'radar_destination_public': ?radarDestinationPublic,
            if (radarPickupPlaceId != null) ...{
              'radar_pickup_place_id': radarPickupPlaceId,
              'radar_destination_place_id': null,
            },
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
    if (AppModeService.modeFor(_client) == AppMode.normal) {
      throw const CarpoolException(AppModeService.driverMessage);
    }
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
    if (AppModeService.modeFor(_client) == AppMode.driver) {
      throw const CarpoolException(AppModeService.normalMessage);
    }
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
      const legacyMessages = {
        'Sila log masuk semula.': 'Please sign in again.',
        'Bilangan seat tidak sah.': 'Choose a valid number of seats.',
        'Ride ini tidak lagi tersedia.': 'This ride is no longer available.',
        'Kau tak boleh join ride sendiri.': 'You cannot join your own ride.',
        'Seat untuk ride ini sudah penuh.':
            'No seats are available on this ride.',
        'Ride ini sudah melepasi waktu departure.':
            'This ride has already departed.',
        'Kau sudah mempunyai seat untuk ride ini.':
            'You already have a seat on this ride.',
      };
      throw CarpoolException(legacyMessages[error.message] ?? error.message);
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
      await _client.rpc(
        'confirm_carpool_cash_payment',
        params: {'p_booking_id': bookingId},
      );
    } on PostgrestException catch (error) {
      throw CarpoolException(error.message);
    }
  }
}

class CarpoolException implements Exception {
  const CarpoolException(this.message);
  final String message;
}
