import 'selected_location.dart';

/// Deployment-configured campus bounds; never infer a campus from the user's GPS.
class CampusPickupArea {
  const CampusPickupArea({
    required this.name,
    required this.south,
    required this.west,
    required this.north,
    required this.east,
    this.boundary = const [],
  });
  final String name;
  final double south, west, north, east;

  /// Public campus outline in [longitude, latitude] order.
  final List<List<double>> boundary;
  double get latitude => (south + north) / 2;
  double get longitude => (west + east) / 2;
  bool contains(SelectedLocation point) {
    if (!point.latitude.isFinite ||
        !point.longitude.isFinite ||
        point.latitude < south ||
        point.latitude > north ||
        point.longitude < west ||
        point.longitude > east) {
      return false;
    }
    if (boundary.isEmpty) return true;
    final x = point.longitude, y = point.latitude;
    var inside = false;
    for (var i = 0, j = boundary.length - 1; i < boundary.length; j = i++) {
      final ax = boundary[j][0], ay = boundary[j][1];
      final bx = boundary[i][0], by = boundary[i][1];
      // Include exact gate/fence points consistently with PostgreSQL polygon.
      final cross = (x - ax) * (by - ay) - (y - ay) * (bx - ax);
      if (cross.abs() < 1e-12 &&
          x >= (ax < bx ? ax : bx) &&
          x <= (ax > bx ? ax : bx) &&
          y >= (ay < by ? ay : by) &&
          y <= (ay > by ? ay : by)) {
        return true;
      }
      if ((ay > y) != (by > y) && x < (bx - ax) * (y - ay) / (by - ay) + ax) {
        inside = !inside;
      }
    }
    return inside;
  }

  bool accepts(SelectedLocation point, String scope) =>
      point.latitude.isFinite &&
      point.longitude.isFinite &&
      point.latitude.abs() <= 90 &&
      point.longitude.abs() <= 180 &&
      (scope == 'inside'
          ? contains(point)
          : scope == 'outside' && !contains(point));
  factory CampusPickupArea.fromMap(Map<String, dynamic> row) =>
      CampusPickupArea(
        name: row['name'] as String,
        boundary: (row['boundary'] as List? ?? [])
            .map((v) => (v as List).map((n) => (n as num).toDouble()).toList())
            .toList(),
        south: (row['south'] as num).toDouble(),
        west: (row['west'] as num).toDouble(),
        north: (row['north'] as num).toDouble(),
        east: (row['east'] as num).toDouble(),
      );
}
