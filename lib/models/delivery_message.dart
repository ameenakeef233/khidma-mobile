class DeliveryMessage {
  const DeliveryMessage({
    required this.id,
    required this.requestId,
    required this.senderId,
    this.message,
    this.imageUrl,
    required this.createdAt,
  });

  final String id;
  final String requestId;
  final String senderId;
  final String? message;
  final String? imageUrl;
  final DateTime createdAt;

  factory DeliveryMessage.fromMap(Map<String, dynamic> map) {
    return DeliveryMessage(
      id: map['id'] as String,
      requestId: map['request_id'] as String,
      senderId: map['sender_id'] as String,
      message: map['message'] as String?,
      imageUrl: map['image_url'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}