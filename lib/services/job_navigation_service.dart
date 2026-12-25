import 'package:geolocator/geolocator.dart';

import 'places_service.dart';

/// Keeps the job's coordinates as the fallback, even when resolving a place name.
class JobNavigationService {
  JobNavigationService({this.places});

  static final shared = JobNavigationService();
  final PlacesService? places;
  final _placeIds = <String, String>{};

  Future<Uri> googleMaps({
    required double lat,
    required double lng,
    required String label,
  }) async {
    final name = label.trim();
    final key = '$lat,$lng|$name';
    var placeId = _placeIds[key];
    if (placeId == null && name.isNotEmpty && name.length <= 200) {
      try {
        placeId = await _findExactPlace(
          lat,
          lng,
          name,
        ).timeout(const Duration(seconds: 3), onTimeout: () => null);
        if (placeId != null) {
          if (_placeIds.length >= 64) _placeIds.remove(_placeIds.keys.first);
          _placeIds[key] = placeId;
        }
      } catch (_) {
        // A failed lookup must not prevent navigating to the original pin.
      }
    }
    return Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '$lat,$lng',
      'destination_place_id': ?placeId,
      'travelmode': 'driving',
      'dir_action': 'navigate',
    });
  }

  Future<String?> _findExactPlace(double lat, double lng, String name) async {
    final service = places ?? PlacesService();
    final suggestions = await service.autocomplete(
      input: name,
      sessionToken: service.createSessionToken(),
      latitude: lat,
      longitude: lng,
    );
    final matches = await Future.wait(
      suggestions.take(3).map((suggestion) async {
        try {
          final place = await service.getPlaceDetails(suggestion.placeId);
          // A name alone can resolve to the wrong branch. Only attach a Google
          // place ID when its point matches the job, to within one metre.
          if (place.placeId.isNotEmpty &&
              place.latitude.isFinite &&
              place.longitude.isFinite &&
              Geolocator.distanceBetween(
                    lat,
                    lng,
                    place.latitude,
                    place.longitude,
                  ) <=
                  1) {
            return place.placeId;
          }
        } catch (_) {
          // Another suggestion may still match if this one is unavailable.
        }
        return null;
      }),
    );
    return matches.whereType<String>().firstOrNull;
  }
}
