class CarpoolBooking {
  const CarpoolBooking({
    required this.id,
    required this.rideId,
    required this.riderId,
    required this.seatsRequested,
    required this.status,
    required this.paymentStatus,
    required this.createdAt,
  });

  final String id;
  final String rideId;
  final String riderId;
  final int seatsRequested;
  final String status;
  final String paymentStatus;
  final DateTime createdAt;

  factory CarpoolBooking.fromMap(Map<String, dynamic> map) {
    return CarpoolBooking(
      id: map['id'] as String,
      rideId: map['ride_id'] as String,
      riderId: map['rider_id'] as String,
      seatsRequested: map['seats_requested'] as int? ?? 1,
      status: map['status'] as String? ?? 'pending',
      paymentStatus: map['payment_status'] as String? ?? 'unpaid',
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}