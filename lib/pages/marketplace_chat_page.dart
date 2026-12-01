import 'package:flutter/material.dart';

import '../services/marketplace_chat_service.dart';
import '../services/marketplace_service.dart';
import '../models/marketplace_order.dart';
import '../widgets/chat_thread.dart';
import '../widgets/meetup_payment_notice.dart';

class MarketplaceChatPage extends StatefulWidget {
  const MarketplaceChatPage({
    super.key,
    required this.orderId,
    required this.otherPartyName,
  });

  final String orderId;
  final String otherPartyName;

  @override
  State<MarketplaceChatPage> createState() => _MarketplaceChatPageState();
}

class _MarketplaceChatPageState extends State<MarketplaceChatPage> {
  final _chatService = MarketplaceChatService();
  late final Future<MarketplaceOrder> _order = MarketplaceService().getOrder(
    widget.orderId,
  );

  late final Stream<List<ChatItem>> _stream = _chatService
      .watchMessages(widget.orderId)
      .map(
        (messages) => messages
            .map(
              (message) => ChatItem(
                senderId: message.senderId,
                text: message.message,
                imageUrl: message.imageUrl,
              ),
            )
            .toList(),
      );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MarketplaceOrder>(
      future: _order,
      builder: (context, snapshot) => ChatThread(
        title: 'Chat with ${widget.otherPartyName}',
        stream: _stream,
        notice: snapshot.data?.dealMethod == 'meetup'
            ? const MeetupPaymentNotice()
            : null,
        onSendText: (text) => _chatService.sendText(widget.orderId, text),
        onSendImage: (file) => _chatService.sendImage(widget.orderId, file),
      ),
    );
  }
}
