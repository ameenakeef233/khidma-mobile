import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/carpool_ride.dart';
import '../models/selected_location.dart';
import 'campus_service.dart';
import 'social_service.dart';

class DestinationCarpoolMatch {
  const DestinationCarpoolMatch({
    required this.ride,
    required this.dropoffDistanceKm,
  });
  final CarpoolRide ride;
  final double dropoffDistanceKm;
}

bool validDestinationCoordinates(double lat, double lng) =>
    lat.isFinite && lng.isFinite && lat.abs() <= 90 && lng.abs() <= 180;

double destinationDistanceKm(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
) {
  if (!validDestinationCoordinates(lat1, lng1) ||
      !validDestinationCoordinates(lat2, lng2)) {
    return double.infinity;
  }
  double rad(double x) => x * math.pi / 180;
  final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return 6371 * 2 * math.asin(math.sqrt(a.clamp(0, 1)));
}

/// Destination discovery is a recommendation, never a reservation or a fare quote.
List<DestinationCarpoolMatch> rankDestinationCarpools(
  Iterable<CarpoolRide> rides,
  SelectedLocation destination, {
  required DateTime now,
  String? excludeDriverId,
  double radiusKm = 1,
  Duration? departureWindow = const Duration(hours: 24),
}) {
  if (!validDestinationCoordinates(
    destination.latitude,
    destination.longitude,
  )) {
    return [];
  }
  final matches = <DestinationCarpoolMatch>[];
  for (final ride in rides) {
    if (ride.driverId == excludeDriverId ||
        !ride.canJoin(now) ||
        !ride.pricePerSeat.isFinite ||
        ride.pricePerSeat < 0) {
      continue;
    }
    if (departureWindow != null &&
        ride.departureAt.isAfter(now.add(departureWindow))) {
      continue;
    }
    final distance = destinationDistanceKm(
      destination.latitude,
      destination.longitude,
      ride.destinationLat,
      ride.destinationLng,
    );
    if (distance <= radiusKm) {
      matches.add(
        DestinationCarpoolMatch(ride: ride, dropoffDistanceKm: distance),
      );
    }
  }
  matches.sort((a, b) {
    final proximity = a.dropoffDistanceKm.compareTo(b.dropoffDistanceKm);
    if (proximity != 0) return proximity;
    final departure = a.ride.departureAt.compareTo(b.ride.departureAt);
    final reputation = compareReputation(
      a.ride.driverReputation,
      b.ride.driverReputation,
    );
    if (reputation != 0) return reputation;
    return departure != 0
        ? departure
        : a.ride.pricePerSeat.compareTo(b.ride.pricePerSeat);
  });
  return matches;
}

class DestinationCarpoolService {
  DestinationCarpoolService({
    SupabaseClient? client,
    DateTime Function()? clock,
  }) : _client = client ?? Supabase.instance.client,
       _clock = clock ?? DateTime.now;
  final SupabaseClient _client;
  final DateTime Function() _clock;

  Future<List<DestinationCarpoolMatch>> findMatches(
    SelectedLocation destination,
  ) async {
    if (!validDestinationCoordinates(
      destination.latitude,
      destination.longitude,
    )) {
      throw const FormatException('Choose a valid destination.');
    }
    final now = _clock();
    final latDelta = 1.05 / 110;
    final longitudeScale = math.cos(destination.latitude * math.pi / 180).abs();
    final lngDelta = longitudeScale < 0.0001
        ? 180.0
        : 1.05 / (110 * longitudeScale);
    var query = _client
        .from('carpool_rides')
        .select()
        .eq('status', 'open')
        .gt('seats_remaining', 0)
        .gt(
          'departure_at',
          now.add(const Duration(minutes: 5)).toUtc().toIso8601String(),
        )
        .lte(
          'departure_at',
          now.add(const Duration(hours: 24)).toUtc().toIso8601String(),
        )
        .gte('destination_lat', destination.latitude - latDelta)
        .lte('destination_lat', destination.latitude + latDelta);
    // At the date line the exact distance filter remains authoritative.
    if (destination.longitude - lngDelta >= -180 &&
        destination.longitude + lngDelta <= 180) {
      query = query
          .gte('destination_lng', destination.longitude - lngDelta)
          .lte('destination_lng', destination.longitude + lngDelta);
    }
    final userId = _client.auth.currentUser?.id;
    if (userId != null) query = query.neq('driver_id', userId);
    final rows = await query.order('departure_at').limit(100);
    final ranks = CampusService.enabled
        ? await SocialService(client: _client)
              .ranks(rows.map((r) => r['driver_id'] as String), role: 'driver')
        : <String, dynamic>{};
    return rankDestinationCarpools(
      rows.map(
        (r) => CarpoolRide.fromMap({
          ...r,
          'driver_reputation': ranks[r['driver_id']],
        }),
      ),
      destination,
      now: now,
      excludeDriverId: userId,
    );
  }
}
