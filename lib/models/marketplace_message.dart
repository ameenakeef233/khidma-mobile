class MarketplaceMessage {
  const MarketplaceMessage({
    required this.id,
    required this.orderId,
    required this.senderId,
    this.message,
    this.imageUrl,
    required this.createdAt,
  });

  final String id;
  final String orderId;
  final String senderId;
  final String? message;
  final String? imageUrl;
  final DateTime createdAt;

  factory MarketplaceMessage.fromMap(Map<String, dynamic> map) {
    return MarketplaceMessage(
      id: map['id'] as String,
      orderId: map['order_id'] as String,
      senderId: map['sender_id'] as String,
      message: map['message'] as String?,
      imageUrl: map['image_url'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}