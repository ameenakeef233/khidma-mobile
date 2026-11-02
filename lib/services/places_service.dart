import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../models/selected_location.dart';
import 'maps_config.dart';
import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart' as geo;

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
  PlacesService({http.Client? client}) : _client = client ?? http.Client();

  static const _baseUrl = 'https://places.googleapis.com/v1';
  final http.Client _client;

  String createSessionToken() {
    final random = Random.secure();
    return List.generate(
      32,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
  }

Future<List<PlaceSuggestion>> autocomplete({
  required String input,
  required String sessionToken,
  required double latitude,
  required double longitude,
}) async {
  if (MapsConfig.placesApiKey.isEmpty) {
    throw const PlacesException('Maps key belum dikonfigurasi untuk Places.');
  }
  final response = await _client.post(
    Uri.parse('$_baseUrl/places:autocomplete'),
    headers: {
      'Content-Type': 'application/json',
      'X-Goog-Api-Key': MapsConfig.placesApiKey,
      'X-Ios-Bundle-Identifier': MapsConfig.iOSBundleId,
    },
    body: jsonEncode({
      'input': input,
      'sessionToken': sessionToken,
      'locationBias': {
        'circle': {
          'center': {'latitude': latitude, 'longitude': longitude},
          'radius': 10000.0,
        },
      },
      'origin': {'latitude': latitude, 'longitude': longitude}, // ← bagi Google kira distance
    }),
  );
  if (response.statusCode != 200) {
    throw PlacesException(_messageFrom(response));
  }
  final suggestions =
      (jsonDecode(response.body)['suggestions'] as List<dynamic>? ?? []);
  final results = suggestions
      .map((item) => item['placePrediction'] as Map<String, dynamic>?)
      .whereType<Map<String, dynamic>>()
      .map((prediction) {
        final text = prediction['text'] as Map<String, dynamic>? ?? {};
        final mainText =
            prediction['structuredFormat']?['mainText']?['text'] as String?;
        final distanceMeters =
            prediction['distanceMeters'] as num?; // ← ambil distance
        return PlaceSuggestion(
          placeId: prediction['placeId'] as String? ?? '',
          name: mainText ?? text['text'] as String? ?? 'Unknown place',
          address: text['text'] as String? ?? '',
          distanceMeters: distanceMeters?.toInt(),
        );
      })
      .where((suggestion) => suggestion.placeId.isNotEmpty)
      .toList();

  // Sort nearest dulu — null distance (jarang jadi) kena last
  results.sort((a, b) {
    if (a.distanceMeters == null) return 1;
    if (b.distanceMeters == null) return -1;
    return a.distanceMeters!.compareTo(b.distanceMeters!);
  });
  return results;
}

  Future<SelectedLocation> getPlaceDetails(String placeId) async {
    if (MapsConfig.placesApiKey.isEmpty) {
      throw const PlacesException('Maps key belum dikonfigurasi untuk Places.');
    }
    final response = await _client.get(
      Uri.parse('$_baseUrl/places/$placeId'),
      headers: {
        'X-Goog-Api-Key': MapsConfig.placesApiKey,
        'X-Ios-Bundle-Identifier': MapsConfig.iOSBundleId,
        'X-Goog-FieldMask': 'id,displayName,formattedAddress,location',
      },
    );
    if (response.statusCode != 200) {
      throw PlacesException(_messageFrom(response));
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final location = data['location'] as Map<String, dynamic>?;
    if (location == null) {
      throw const PlacesException('Lokasi ini tidak mempunyai koordinat.');
    }
    return SelectedLocation(
      placeId: data['id'] as String? ?? placeId,
      name:
          (data['displayName'] as Map<String, dynamic>?)?['text'] as String? ??
          'Selected location',
      address: data['formattedAddress'] as String? ?? '',
      latitude: (location['latitude'] as num).toDouble(),
      longitude: (location['longitude'] as num).toDouble(),
    );
  }


  Future<String> reverseGeocode(double lat, double lng) async {
    try {
      final list = await geo.placemarkFromCoordinates(lat, lng);
      if (list.isNotEmpty) {
        final p = list.first;
        final parts = <String>[
          if ((p.name ?? '').isNotEmpty) p.name!,
          if ((p.street ?? '').isNotEmpty && p.street != p.name) p.street!,
          if ((p.locality ?? '').isNotEmpty) p.locality!,
        ];
        if (parts.isNotEmpty) return parts.join(', ');
      }
    } catch (error) {
      debugPrint('GEOCODE ERROR: $error');
    }
    return 'Current Location';
  }

  String _messageFrom(http.Response response) {
    try {
      return (jsonDecode(response.body)['error']?['message'] as String?) ??
          'Places request gagal.';
    } catch (_) {
      return 'Places request gagal.';
    }
  }
}

class PlacesException implements Exception {
  const PlacesException(this.message);
  final String message;
}
