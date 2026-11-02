class MarketplaceListing {
  const MarketplaceListing({
    required this.id,
    required this.sellerId,
    required this.name,
    this.description,
    required this.price,
    this.location,
    this.category,
    this.imageUrl,
    required this.status,
    required this.dealMethod,
    this.codFee,
    this.meetupInfo,
    this.pickupName,
    this.pickupLat,
    this.pickupLng,
    required this.createdAt,
  });

  final String id;
  final String sellerId;
  final String name;
  final String? description;
  final double price;
  final String? location;
  final String? category;
  final String? imageUrl;
  final String status;
  final String dealMethod;
  final double? codFee;
  final String? meetupInfo;
  final String? pickupName;
  final double? pickupLat;
  final double? pickupLng;
  final DateTime createdAt;

  factory MarketplaceListing.fromMap(Map<String, dynamic> map) {
    return MarketplaceListing(
      id: map['id'] as String,
      sellerId: map['seller_id'] as String,
      name: map['name'] as String? ?? '',
      description: map['description'] as String?,
      price: (map['price'] as num?)?.toDouble() ?? 0,
      location: map['location'] as String?,
      category: map['category'] as String?,
      imageUrl: map['image_url'] as String?,
      status: map['status'] as String? ?? 'available',
      dealMethod: map['deal_method'] as String? ?? 'meetup',
      codFee: (map['cod_fee'] as num?)?.toDouble(),
      meetupInfo: map['meetup_info'] as String?,
      pickupName: map['pickup_name'] as String?,
      pickupLat: (map['pickup_lat'] as num?)?.toDouble(),
      pickupLng: (map['pickup_lng'] as num?)?.toDouble(),
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}