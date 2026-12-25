import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../models/selected_location.dart';
import 'routes_service.dart';

/// Static journey previews share requests; live tracking and fare quotes stay fresh.
class RoutePreviewService {
  RoutePreviewService({this.routes, this.now = DateTime.now});

  static final shared = RoutePreviewService();
  final RoutesService? routes;
  final DateTime Function() now;
  final _cache = <String, ({DateTime fetched, List<LatLng> points})>{};
  final _pending = <String, Future<List<LatLng>>>{};

  Future<List<LatLng>> load({
    required SelectedLocation pickup,
    required SelectedLocation destination,
  }) async {
    final key =
        '${pickup.latitude},${pickup.longitude}|'
        '${destination.latitude},${destination.longitude}';
    final cached = _cache[key];
    if (cached != null &&
        now().difference(cached.fetched) < const Duration(minutes: 5)) {
      return cached.points;
    }
    final pending = _pending[key];
    if (pending != null) return pending;
    final request = _fetch(pickup, destination);
    _pending[key] = request;
    try {
      final points = await request;
      if (_cache.length >= 32) _cache.remove(_cache.keys.first);
      _cache[key] = (fetched: now(), points: points);
      return points;
    } finally {
      _pending.remove(key);
    }
  }

  Future<List<LatLng>> _fetch(
    SelectedLocation pickup,
    SelectedLocation destination,
  ) async {
    final route = await (routes ?? RoutesService())
        .computeRoute(pickup: pickup, destination: destination)
        .timeout(const Duration(seconds: 10));
    final points = decodeRoutePolyline(route.encodedPolyline);
    if (points.length < 2) {
      throw const RoutesException('No road route was returned.');
    }
    return List.unmodifiable(points);
  }
}

/// Decode Google's E5 coordinate deltas, rejecting incomplete geometry.
List<LatLng> decodeRoutePolyline(String encoded) {
  final points = <LatLng>[];
  var index = 0, lat = 0, lng = 0;
  int? delta() {
    var value = 0, shift = 0;
    while (index < encoded.length && shift <= 30) {
      final byte = encoded.codeUnitAt(index++) - 63;
      if (byte < 0 || byte > 63) return null;
      value |= (byte & 31) << shift;
      if (byte < 32) return value.isOdd ? ~(value >> 1) : value >> 1;
      shift += 5;
    }
    return null;
  }

  while (index < encoded.length) {
    final dLat = delta(), dLng = delta();
    if (dLat == null || dLng == null) return [];
    lat += dLat;
    lng += dLng;
    if (lat.abs() > 9000000 || lng.abs() > 18000000) return [];
    points.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return points;
}
