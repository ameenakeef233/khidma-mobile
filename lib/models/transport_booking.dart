class TransportBooking {
  const TransportBooking({
    required this.id,
    required this.riderId,
    this.driverId,
    required this.pickupName,
    required this.pickupLat,
    required this.pickupLng,
    required this.destinationName,
    this.destinationLat,
    this.destinationLng,
    required this.distanceKm,
    required this.fare,
    required this.status,
    required this.paymentStatus,
    required this.scheduledAt,
  });

  final String id;
  final String riderId;
  final String? driverId;
  final String pickupName;
  final double pickupLat;
  final double pickupLng;
  final String destinationName;
  final double? destinationLat;
  final double? destinationLng;
  final double distanceKm;
  final double fare;
  final String status;
  final String paymentStatus;
  final DateTime scheduledAt;

  factory TransportBooking.fromMap(Map<String, dynamic> map) {
    return TransportBooking(
      id: map['id'] as String,
      riderId: map['rider_id'] as String,
      driverId: map['driver_id'] as String?,
      pickupName: map['pickup_name'] as String? ?? '',
      pickupLat: (map['pickup_lat'] as num?)?.toDouble() ?? 0,
      pickupLng: (map['pickup_lng'] as num?)?.toDouble() ?? 0,
      destinationName: map['destination_name'] as String? ?? '',
      destinationLat: (map['destination_lat'] as num?)?.toDouble(),
      destinationLng: (map['destination_lng'] as num?)?.toDouble(),
      distanceKm: (map['distance_km'] as num?)?.toDouble() ?? 0,
      fare: (map['fare'] as num?)?.toDouble() ?? 0,
      status: map['status'] as String? ?? 'finding_driver',
      paymentStatus: map['payment_status'] as String? ?? 'unpaid',
      scheduledAt: DateTime.parse(map['scheduled_at'] as String),
    );
  }
}