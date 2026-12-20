import '../models/carpool_ride.dart';
import '../models/selected_location.dart';
import 'carpool_service.dart';
import 'routes_service.dart';
import 'fare_service.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

class RadarPublicPlace {
  const RadarPublicPlace({
    required this.placeId,
    required this.name,
    required this.latitude,
    required this.longitude,
  });
  final String placeId, name;
  final double latitude, longitude;
  factory RadarPublicPlace.fromMap(Map<String, dynamic> row) =>
      RadarPublicPlace(
        placeId: row['place_id'] as String,
        name: row['name'] as String,
        latitude: (row['lat'] as num).toDouble(),
        longitude: (row['lng'] as num).toDouble(),
      );
}

/// Read-only approved public places; source records reference IDs, never GPS.
class RadarPublicationService {
  RadarPublicationService({SupabaseClient? client})
    : client = client ?? Supabase.instance.client;
  final SupabaseClient client;
  Future<List<RadarPublicPlace>> places() async =>
      (await client
              .from('campus_radar_places')
              .select()
              .eq('active', true)
              .order('name'))
          .map(RadarPublicPlace.fromMap)
          .toList();
  Future<Map<String, dynamic>> points(String kind, String id) async {
    final carpool = kind == 'carpool';
    if (!carpool && kind != 'listing') {
      throw StateError('Unsupported Radar category.');
    }
    final user = client.auth.currentUser?.id;
    if (user == null) throw StateError('Please sign in again.');
    return await client
        .from(carpool ? 'carpool_rides' : 'marketplace_listings')
        .select(
          carpool
              ? 'radar_destination_public,destination_name'
              : 'radar_location_public,pickup_name,condition',
        )
        .eq('id', id)
        .eq(carpool ? 'driver_id' : 'seller_id', user)
        .single();
  }

  Future<void> setVisibility(String kind, String id, bool visible) async {
    final carpool = kind == 'carpool';
    if (!carpool && kind != 'listing')
      throw StateError('Unsupported Radar category.');
    final user = client.auth.currentUser?.id;
    if (user == null) throw StateError('Please sign in again.');
    final rows = await client
        .from(carpool ? 'carpool_rides' : 'marketplace_listings')
        .update({
          carpool ? 'radar_destination_public' : 'radar_location_public':
              visible,
          if (!carpool) 'radar_meetup_place_id': null,
        })
        .eq('id', id)
        .eq(carpool ? 'driver_id' : 'seller_id', user)
        .select('id');
    if (rows.isEmpty)
      throw StateError('This item is unavailable or no longer belongs to you.');
  }

  Future<void> updatePoints(String kind, String id, String pickup) async {
    final carpool = kind == 'carpool';
    if (!carpool && kind != 'listing') {
      throw StateError('Unsupported Radar category.');
    }
    final user = client.auth.currentUser?.id;
    if (user == null) throw StateError('Please sign in again.');
    if (carpool) {
      final row = await client
          .from('carpool_rides')
          .select()
          .eq('id', id)
          .eq('driver_id', user)
          .maybeSingle();
      if (row == null) {
        throw StateError(
          'This ride is unavailable or no longer belongs to you.',
        );
      }
      final ride = CarpoolRide.fromMap(row);
      if (ride.status != 'open' ||
          ride.seatsRemaining != ride.totalSeats ||
          !ride.departureAt.isAfter(DateTime.now())) {
        throw StateError(
          'Pickup can only change before passengers join and before departure.',
        );
      }
      final approved = (await places())
          .where((p) => p.placeId == pickup)
          .firstOrNull;
      if (approved == null) {
        throw StateError('Choose an available public pickup.');
      }
      final origin = SelectedLocation(
        placeId: approved.placeId,
        name: approved.name,
        address: approved.name,
        latitude: approved.latitude,
        longitude: approved.longitude,
      );
      final destination = SelectedLocation(
        placeId: 'existing_destination',
        name: ride.destinationName,
        address: '',
        latitude: ride.destinationLat,
        longitude: ride.destinationLng,
      );
      final route = await RoutesService(client: client)
          .computeRoute(pickup: origin, destination: destination);
      await CarpoolService(client: client).updateRide(
        rideId: id,
        expectedTotalSeats: ride.totalSeats,
        pickupName: origin.name,
        pickupLat: origin.latitude,
        pickupLng: origin.longitude,
        destinationName: ride.destinationName,
        destinationLat: ride.destinationLat,
        destinationLng: ride.destinationLng,
        departureAt: ride.departureAt,
        totalSeats: ride.totalSeats,
        pricePerSeat: FareService.carpoolPerSeat(
          route.distanceKm,
          ride.totalSeats,
        ),
        notes: ride.notes,
        radarPickupPlaceId: pickup,
      );
      return;
    }
    final rows = await client
        .from('marketplace_listings')
        .update({'radar_meetup_place_id': pickup})
        .eq('id', id)
        .eq('seller_id', user)
        .select('id');
    if (rows.isEmpty) {
      throw StateError('This item is unavailable or no longer belongs to you.');
    }
  }
}
