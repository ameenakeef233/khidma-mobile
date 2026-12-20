import 'package:flutter/material.dart';

import 'service_conversation_page.dart';

class DeliveryChatPage extends StatelessWidget {
  const DeliveryChatPage({
    super.key,
    required this.requestId,
    required this.otherPartyName,
    this.otherPartyId,
  });
  final String requestId, otherPartyName;
  final String? otherPartyId;
  @override
  Widget build(BuildContext context) =>
      ServiceConversationPage(kind: 'delivery', id: requestId);
}
