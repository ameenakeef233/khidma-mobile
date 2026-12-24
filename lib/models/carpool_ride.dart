class CarpoolRide {
  const CarpoolRide({
    this.driverReputation,
    required this.id,
    this.driverChangedAt,
    required this.driverId,
    required this.pickupName,
    required this.pickupLat,
    required this.pickupLng,
    required this.destinationName,
    this.destinationLat = 0,
    this.destinationLng = 0,
    required this.departureAt,
    required this.totalSeats,
    required this.seatsRemaining,
    required this.pricePerSeat,
    this.notes,
    this.radarPickupPlaceId,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final Map<String, dynamic>? driverReputation;
  final DateTime? driverChangedAt;
  final String driverId;
  final String pickupName;
  final double pickupLat;
  final double pickupLng;
  final String destinationName;
  final double destinationLat;
  final double destinationLng;
  final DateTime departureAt;
  final int totalSeats;
  final int seatsRemaining;
  final double pricePerSeat;
  final String? notes;
  final String? radarPickupPlaceId;
  final String status;
  final DateTime createdAt;

  bool get isPreStart => status == 'open' || status == 'full';
  bool get canStart => isPreStart;
  bool get canComplete => status == 'in_progress';
  bool get isFinished => {'completed', 'cancelled', 'expired'}.contains(status);
  // Departure limits joining; only a terminal ride status ends an active trip.
  bool get isActive => isPreStart || status == 'in_progress';
  bool canJoin(DateTime now) =>
      status == 'open' &&
      seatsRemaining > 0 &&
      departureAt.isAfter(now.add(const Duration(minutes: 5)));
  bool isManageable(DateTime now) => isActive;
  bool canLeave(String bookingStatus, String paymentStatus, DateTime now) =>
      isPreStart &&
      bookingStatus == 'accepted' &&
      paymentStatus != 'paid' &&
      departureAt.isAfter(now.add(const Duration(hours: 1)));
  bool isLateCancellation(DateTime now) =>
      !departureAt.isAfter(now.add(const Duration(minutes: 15)));
  String journeyStatus(String bookingStatus) =>
      bookingStatus == 'accepted' && (status == 'in_progress' || isFinished)
      ? status
      : bookingStatus;

  factory CarpoolRide.fromMap(Map<String, dynamic> map) {
    return CarpoolRide(
      driverReputation: map['driver_reputation'] == null
          ? null
          : Map<String, dynamic>.from(map['driver_reputation']),
      id: map['id'] as String,
      driverChangedAt: DateTime.tryParse(
        map['driver_changed_at'] as String? ?? '',
      ),
      driverId: map['driver_id'] as String,
      pickupName: map['pickup_name'] as String? ?? '',
      pickupLat: (map['pickup_lat'] as num?)?.toDouble() ?? 0,
      pickupLng: (map['pickup_lng'] as num?)?.toDouble() ?? 0,
      destinationName: map['destination_name'] as String? ?? '',
      destinationLat: (map['destination_lat'] as num?)?.toDouble() ?? 0,
      destinationLng: (map['destination_lng'] as num?)?.toDouble() ?? 0,
      departureAt: DateTime.parse(map['departure_at'] as String),
      totalSeats: map['total_seats'] as int? ?? 0,
      seatsRemaining: map['seats_remaining'] as int? ?? 0,
      pricePerSeat: (map['price_per_seat'] as num?)?.toDouble() ?? 0,
      notes: map['notes'] as String?,
      radarPickupPlaceId: map['radar_pickup_place_id'] as String?,
      status: map['status'] as String? ?? 'open',
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
