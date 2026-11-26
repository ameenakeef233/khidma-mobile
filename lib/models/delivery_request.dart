class DeliveryRequest {
  const DeliveryRequest({
    required this.id,
    required this.riderId,
    this.driverId,
    required this.pickupName,
    required this.pickupLat,
    required this.pickupLng,
    required this.destinationName,
    this.destinationLat = 0,
    this.destinationLng = 0,
    required this.category,
    required this.instructions,
    required this.distanceKm,
    required this.fare,
    required this.status,
    required this.paymentStatus,
    required this.createdAt,
    this.itemBudget,
    this.itemCost,
    this.receiptUrl,
  });

  final String id;
  final String riderId;
  final String? driverId;
  final String pickupName;
  final double pickupLat;
  final double pickupLng;
  final String destinationName;
  final double destinationLat;
  final double destinationLng;
  final String category;
  final String instructions;
  final double distanceKm;
  final double fare;
  final String status;
  final String paymentStatus;
  final DateTime createdAt;
  final double? itemBudget;
  final double? itemCost;
  final String? receiptUrl;

  factory DeliveryRequest.fromMap(Map<String, dynamic> map) {
    return DeliveryRequest(
      id: map['id'] as String,
      riderId: map['rider_id'] as String,
      driverId: map['driver_id'] as String?,
      pickupName: map['pickup_name'] as String? ?? '',
      pickupLat: (map['pickup_lat'] as num?)?.toDouble() ?? 0,
      pickupLng: (map['pickup_lng'] as num?)?.toDouble() ?? 0,
      destinationName: map['destination_name'] as String? ?? '',
      destinationLat: (map['destination_lat'] as num?)?.toDouble() ?? 0,
      destinationLng: (map['destination_lng'] as num?)?.toDouble() ?? 0,
      category: map['category'] as String? ?? 'others',
      instructions: map['instructions'] as String? ?? '',
      distanceKm: (map['distance_km'] as num?)?.toDouble() ?? 0,
      fare: (map['fare'] as num?)?.toDouble() ?? 0,
      status: map['status'] as String? ?? 'finding_driver',
      paymentStatus: map['payment_status'] as String? ?? 'unpaid',
      createdAt: DateTime.parse(map['created_at'] as String),
      itemBudget: (map['item_budget'] as num?)?.toDouble(),
      itemCost: (map['item_cost'] as num?)?.toDouble(),
      receiptUrl: map['receipt_url'] as String?,
    );
  }
}