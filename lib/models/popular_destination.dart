class PopularDestination {
  const PopularDestination({
    required this.name,
    required this.lat,
    required this.lng,
    required this.tripCount,
  });

  final String name;
  final double lat;
  final double lng;
  final int tripCount;

  factory PopularDestination.fromMap(Map<String, dynamic> map) {
    return PopularDestination(
      name: map['destination_name'] as String? ?? '',
      lat: (map['destination_lat'] as num?)?.toDouble() ?? 0,
      lng: (map['destination_lng'] as num?)?.toDouble() ?? 0,
      tripCount: map['trip_count'] as int? ?? 0,
    );
  }
}