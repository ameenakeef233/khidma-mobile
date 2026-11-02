class RouteResult {
  const RouteResult({
    required this.distanceKm,
    required this.duration,
    required this.encodedPolyline,
  });

  final double distanceKm;
  final String? duration;
  final String encodedPolyline;
}
