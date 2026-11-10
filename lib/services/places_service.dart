
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/selected_location.dart';

class PlaceSuggestion {
  const PlaceSuggestion({
    required this.placeId,
    required this.name,
    required this.address,
    required this.distanceMeters,
  });

  final String placeId;
  final String name;
  final String address;
  final int? distanceMeters;
}

class PlacesService {
  PlacesService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String createSessionToken() {
    final random = Random.secure();
    return List.generate(
      32,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
  }

  Future<Map<String, dynamic>> _invoke(
    Map<String, dynamic> body,
  ) async {
    try {
      final result = await _client.functions.invoke(
        'google-location',
        body: body,
      );

      if (result.data is! Map) {
        throw const PlacesException('Respons lokasi tidak sah.');
      }

      return Map<String, dynamic>.from(result.data as Map);
    } on PlacesException {
      rethrow;
    } catch (error) {
      throw PlacesException('Permintaan lokasi gagal: $error');
    }
  }

  Future<List<PlaceSuggestion>> autocomplete({
    required String input,
    required String sessionToken,
    required double latitude,
    required double longitude,
  }) async {
    final data = await _invoke({
      'action': 'autocomplete',
      'input': input,
      'sessionToken': sessionToken,
      'latitude': latitude,
      'longitude': longitude,
    });

    final suggestions =
        (data['suggestions'] as List<dynamic>? ?? []);

    final results = suggestions
        .map((item) => item['placePrediction'] as Map<String, dynamic>?)
        .whereType<Map<String, dynamic>>()
        .map((prediction) {
          final text = prediction['text'] as Map<String, dynamic>? ?? {};
          final mainText =
              prediction['structuredFormat']?['mainText']?['text'] as String?;
          final distanceMeters = prediction['distanceMeters'] as num?;

          return PlaceSuggestion(
            placeId: prediction['placeId'] as String? ?? '',
            name: mainText ?? text['text'] as String? ?? 'Unknown place',
            address: text['text'] as String? ?? '',
            distanceMeters: distanceMeters?.toInt(),
          );
        })
        .where((suggestion) => suggestion.placeId.isNotEmpty)
        .toList();

    results.sort((a, b) {
      if (a.distanceMeters == null && b.distanceMeters == null) {
        return 0;
      }
      if (a.distanceMeters == null) return 1;
      if (b.distanceMeters == null) return -1;

      return a.distanceMeters!.compareTo(b.distanceMeters!);
    });

    return results;
  }

  Future<SelectedLocation> getPlaceDetails(String placeId) async {
    final data = await _invoke({
      'action': 'place-details',
      'placeId': placeId,
    });

    final latitude = data['latitude'];
    final longitude = data['longitude'];

    if (latitude is! num || longitude is! num) {
      throw const PlacesException(
        'Lokasi ini tidak mempunyai koordinat.',
      );
    }

    return SelectedLocation(
      placeId: data['placeId'] as String? ?? placeId,
      name: data['name'] as String? ?? 'Selected location',
      address: data['address'] as String? ?? '',
      latitude: latitude.toDouble(),
      longitude: longitude.toDouble(),
    );
  }

  Future<String> reverseGeocode(double lat, double lng) async {
    try {
      final data = await _invoke({
        'action': 'reverse-geocode',
        'latitude': lat,
        'longitude': lng,
      });

      return data['address'] as String? ?? 'Current Location';
    } catch (error) {
      // Kekalkan fallback asal jika reverse geocoding gagal.
      return 'Current Location';
    }
  }
}

class PlacesException implements Exception {
  const PlacesException(this.message);

  final String message;

  @override
  String toString() => message;
}
