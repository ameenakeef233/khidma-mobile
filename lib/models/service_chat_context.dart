/// The selected transaction for a message; the conversation remains per person.
class ServiceChatContext {
  const ServiceChatContext({
    required this.kind,
    required this.id,
    required this.title,
    required this.targetId,
    this.peerId,
    this.peerName,
    this.isProvider = false,
  });
  final String kind, id, title, targetId;
  final String? peerId, peerName;
  final bool isProvider;

  String get label => switch (kind) {
    'transport' => 'Solo ride · Booking',
    'carpool' => 'Carpool · Booking',
    'delivery' => 'Delivery · Order',
    'marketplace' => 'Marketplace · Purchase',
    _ => 'Service',
  };
  String get reference => id.replaceAll('-', '').substring(0, 8).toUpperCase();

  factory ServiceChatContext.fromMap(Map<String, dynamic> row) =>
      ServiceChatContext(
        kind: row['kind'] as String,
        id: row['id'] as String,
        title: row['title'] as String? ?? 'Service details',
        targetId: row['target_id'] as String,
        peerId: row['peer_id'] as String?,
        peerName: row['peer_name'] as String?,
        isProvider: row['is_provider'] == true,
      );

  static ServiceChatContext? fromMessage(Map<String, dynamic> row) =>
      row['service_kind'] == null
      ? null
      : ServiceChatContext(
          kind: row['service_kind'] as String,
          id: row['service_id'] as String,
          title: row['service_title'] as String? ?? 'Service details',
          targetId: row['service_target_id'] as String,
        );
}
