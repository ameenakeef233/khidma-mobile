class MarketplaceListing {
  const MarketplaceListing({
    this.sellerReputation,
    this.condition,
    this.fulfillmentMethod,
    this.radarLocationPublic = false,
    required this.id,
    required this.sellerId,
    required this.name,
    this.description,
    required this.price,
    this.location,
    this.category,
    this.imageUrl,
    this.imageUrls = const [],
    required this.status,
    required this.dealMethod,
    this.codFee,
    this.meetupInfo,
    this.pickupName,
    this.pickupLat,
    this.pickupLng,
    required this.createdAt,
  });

  final String? condition, fulfillmentMethod;
  final bool radarLocationPublic;
  bool get sellerShips => dealMethod == 'cod' || fulfillmentMethod == 'seller';
  static const conditions = {
    'brand_new': 'Brand new',
    'like_new': 'Like new',
    'lightly_used': 'Lightly used',
    'well_used': 'Well used',
    'heavily_used': 'Heavily used',
  };
  String? get conditionLabel => conditions[condition];
  final String id;
  final Map<String, dynamic>? sellerReputation;
  final String sellerId;
  final String name;
  final String? description;
  final double price;
  final String? location;
  final String? category;
  static const maxImages = 5;
  final String? imageUrl;
  final List<String> imageUrls;
  List<String> get photos => [
    if (imageUrl?.isNotEmpty == true) imageUrl!,
    ...imageUrls.where((url) => url.isNotEmpty && url != imageUrl),
  ].toSet().toList();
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
      sellerReputation: map['seller_reputation'] == null
          ? null
          : Map<String, dynamic>.from(map['seller_reputation']),
      condition: map['condition'] as String?,
      fulfillmentMethod: map['fulfillment_method'] as String?,
      radarLocationPublic: map['radar_location_public'] == true,
      id: map['id'] as String,
      sellerId: map['seller_id'] as String,
      name: map['name'] as String? ?? '',
      description: map['description'] as String?,
      price: (map['price'] as num?)?.toDouble() ?? 0,
      location: map['location'] as String?,
      category: map['category'] as String?,
      imageUrl: map['image_url'] as String?,
      imageUrls: List<String>.from(map['image_urls'] as List? ?? const []),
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
