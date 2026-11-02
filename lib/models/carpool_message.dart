class CarpoolMessage {
  const CarpoolMessage({
    required this.id,
    required this.bookingId,
    required this.senderId,
    this.message,
    this.imageUrl,
    required this.createdAt,
  });

  final String id;
  final String bookingId;
  final String senderId;
  final String? message;
  final String? imageUrl;
  final DateTime createdAt;

  factory CarpoolMessage.fromMap(Map<String, dynamic> map) {
    return CarpoolMessage(
      id: map['id'] as String,
      bookingId: map['booking_id'] as String,
      senderId: map['sender_id'] as String,
      message: map['message'] as String?,
      imageUrl: map['image_url'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}