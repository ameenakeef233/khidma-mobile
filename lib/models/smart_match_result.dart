class SmartMatchResult {
  const SmartMatchResult({this.match, this.explanation});

  final SmartMatchCarpool? match;
  final String? explanation;

  factory SmartMatchResult.fromMap(Map<String, dynamic> map) {
    final matchMap = map['match'] as Map<String, dynamic>?;
    return SmartMatchResult(
      match: matchMap == null ? null : SmartMatchCarpool.fromMap(matchMap),
      explanation: map['explanation'] as String?,
    );
  }
}

class SmartMatchCarpool {
  const SmartMatchCarpool({
    required this.rideId,
    required this.driverId,
    required this.pickupName,
    required this.destinationName,
    required this.departureAt,
    required this.pricePerSeat,
    required this.seatsRemaining,
  });

  final String rideId;
  final String driverId;
  final String pickupName;
  final String destinationName;
  final DateTime departureAt;
  final double pricePerSeat;
  final int seatsRemaining;

  factory SmartMatchCarpool.fromMap(Map<String, dynamic> map) {
    return SmartMatchCarpool(
      rideId: map['rideId'] as String,
      driverId: map['driverId'] as String,
      pickupName: map['pickupName'] as String? ?? '',
      destinationName: map['destinationName'] as String? ?? '',
      departureAt: DateTime.parse(map['departureAt'] as String),
      pricePerSeat: (map['pricePerSeat'] as num).toDouble(),
      seatsRemaining: map['seatsRemaining'] as int,
    );
  }
}