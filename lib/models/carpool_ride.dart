class CarpoolRide {
  const CarpoolRide({
    required this.id,
    required this.driverId,
    required this.pickupName,
    required this.pickupLat,
    required this.pickupLng,
    required this.destinationName,
    required this.departureAt,
    required this.totalSeats,
    required this.seatsRemaining,
    required this.pricePerSeat,
    this.notes,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String driverId;
  final String pickupName;
  final double pickupLat;
  final double pickupLng;
  final String destinationName;
  final DateTime departureAt;
  final int totalSeats;
  final int seatsRemaining;
  final double pricePerSeat;
  final String? notes;
  final String status;
  final DateTime createdAt;

  factory CarpoolRide.fromMap(Map<String, dynamic> map) {
    return CarpoolRide(
      id: map['id'] as String,
      driverId: map['driver_id'] as String,
      pickupName: map['pickup_name'] as String? ?? '',
      pickupLat: (map['pickup_lat'] as num?)?.toDouble() ?? 0,
      pickupLng: (map['pickup_lng'] as num?)?.toDouble() ?? 0,
      destinationName: map['destination_name'] as String? ?? '',
      departureAt: DateTime.parse(map['departure_at'] as String),
      totalSeats: map['total_seats'] as int? ?? 0,
      seatsRemaining: map['seats_remaining'] as int? ?? 0,
      pricePerSeat: (map['price_per_seat'] as num?)?.toDouble() ?? 0,
      notes: map['notes'] as String?,
      status: map['status'] as String? ?? 'open',
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}