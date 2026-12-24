class DeliveryRequest {
  const DeliveryRequest({
    this.riderReputation,
    required this.id,
    this.driverChangedAt,
    this.paymentMethod,
    required this.riderId,
    this.driverId,
    required this.pickupName,
    required this.pickupLat,
    required this.pickupLng,
    required this.destinationName,
    this.destinationRemark,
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
    this.foodItems = const [],
    this.pickupScope,
  });

  final String id;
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
  final double destinationLat;
  final double destinationLng;
  final String category;
  final String instructions;
  final List<String> foodItems;
  final String? pickupScope;
  String get runnerSummary => [
    if (foodItems.isNotEmpty) foodItems.join(', '),
    if (instructions.isNotEmpty) instructions,
  ].join(' · ');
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
      riderReputation: map['rider_reputation'] == null
          ? null
          : Map<String, dynamic>.from(map['rider_reputation']),
      id: map['id'] as String,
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
      destinationLat: (map['destination_lat'] as num?)?.toDouble() ?? 0,
      destinationLng: (map['destination_lng'] as num?)?.toDouble() ?? 0,
      category: map['category'] as String? ?? 'others',
      instructions: map['instructions'] as String? ?? '',
      foodItems: List<String>.from(map['food_items'] ?? const []),
      pickupScope: map['pickup_scope'] as String?,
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
