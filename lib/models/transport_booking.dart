class TransportBooking {
  const TransportBooking({
    this.riderReputation,
    this.createdAt,
    required this.id,
    this.driverChangedAt,
    this.paymentMethod,
    this.pickupPhase = 'assigned',
    required this.riderId,
    this.driverId,
    required this.pickupName,
    required this.pickupLat,
    required this.pickupLng,
    required this.destinationName,
    this.destinationRemark,
    this.destinationLat,
    this.destinationLng,
    required this.distanceKm,
    required this.fare,
    required this.status,
    required this.paymentStatus,
    required this.scheduledAt,
  });

  final String id;
  final DateTime? createdAt;
  final Map<String, dynamic>? riderReputation;
  final DateTime? driverChangedAt;
  final String? paymentMethod;
  final String riderId;
  final String? driverId;
  final String pickupName;
  final double pickupLat;
  final double pickupLng;
  final String destinationName;
  final String? destinationRemark;
  final double? destinationLat;
  final double? destinationLng;
  final double distanceKm;
  final double fare;
  final String status;
  final String pickupPhase;

  String get progressTitle => switch (status) {
    'accepted' => switch (pickupPhase) {
      'heading_to_pickup' => 'Heading to pickup',
      'picked_up' => 'Passenger picked up',
      _ => 'Driver assigned',
    },
    'in_progress' => 'Heading to destination',
    'completed' => 'Trip completed',
    'cancelled' => 'Booking cancelled',
    _ => 'Finding a driver...',
  };

  String get nextActionLabel => status == 'in_progress'
      ? 'Drop off'
      : switch (pickupPhase) {
          'heading_to_pickup' => 'Confirm pickup',
          'picked_up' => 'Head to destination',
          _ => 'Head to pickup',
        };

  bool get canCancel =>
      status == 'finding_driver' ||
      (status == 'accepted' && pickupPhase != 'picked_up');
  final String paymentStatus;
  final DateTime scheduledAt;

  factory TransportBooking.fromMap(Map<String, dynamic> map) {
    return TransportBooking(
      riderReputation: map['rider_reputation'] == null
          ? null
          : Map<String, dynamic>.from(map['rider_reputation']),
      id: map['id'] as String,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? ''),
      paymentMethod: map['payment_method'] as String?,
      driverChangedAt: DateTime.tryParse(
        map['driver_changed_at'] as String? ?? '',
      ),
      riderId: map['rider_id'] as String,
      driverId: map['driver_id'] as String?,
      pickupName: map['pickup_name'] as String? ?? '',
      pickupLat: (map['pickup_lat'] as num?)?.toDouble() ?? 0,
      pickupLng: (map['pickup_lng'] as num?)?.toDouble() ?? 0,
      destinationName: map['destination_name'] as String? ?? '',
      destinationRemark: map['destination_remark'] as String?,
      destinationLat: (map['destination_lat'] as num?)?.toDouble(),
      destinationLng: (map['destination_lng'] as num?)?.toDouble(),
      distanceKm: (map['distance_km'] as num?)?.toDouble() ?? 0,
      fare: (map['fare'] as num?)?.toDouble() ?? 0,
      pickupPhase: map['pickup_phase'] as String? ?? 'assigned',
      status: map['status'] as String? ?? 'finding_driver',
      paymentStatus: map['payment_status'] as String? ?? 'unpaid',
      scheduledAt: DateTime.parse(map['scheduled_at'] as String),
    );
  }
}
