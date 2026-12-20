class UnifiedConversation {
  const UnifiedConversation({
    required this.conversationId,
    required this.sourceType,
    required this.otherPartyId,
    this.lastMessage,
    this.otherPartyName,
    this.lastMessageAt,
  });

  final String conversationId;
  final String sourceType;
  final String? otherPartyId;
  final String? lastMessage;
  final String? otherPartyName;
  final DateTime? lastMessageAt;

  factory UnifiedConversation.fromMap(Map<String, dynamic> map) {
    return UnifiedConversation(
      conversationId: map['conversation_id'] as String,
      sourceType: map['source_type'] as String,
      otherPartyId: map['other_party_id'] as String?,
      otherPartyName: map['other_party_name'] as String?,
      lastMessage: map['last_message'] as String?,
      lastMessageAt: map['last_message_at'] == null
          ? null
          : DateTime.parse(map['last_message_at'] as String),
    );
  }
}
