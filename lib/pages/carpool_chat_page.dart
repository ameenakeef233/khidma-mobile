import 'package:flutter/material.dart';

import 'service_conversation_page.dart';

class CarpoolChatPage extends StatelessWidget {
  const CarpoolChatPage({
    super.key,
    required this.bookingId,
    required this.otherPartyName,
    this.otherPartyId,
  });
  final String bookingId, otherPartyName;
  final String? otherPartyId;
  @override
  Widget build(BuildContext context) =>
      ServiceConversationPage(kind: 'carpool', id: bookingId);
}
