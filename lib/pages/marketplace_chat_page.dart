import 'dart:io';

import 'package:flutter/material.dart';

import '../services/marketplace_chat_service.dart';
import '../widgets/chat_thread.dart';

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
    return ChatThread(
      title: 'Chat with ${widget.otherPartyName}',
      stream: _stream,
      onSendText: (text) => _chatService.sendText(widget.orderId, text),
      onSendImage: (file) => _chatService.sendImage(widget.orderId, file),
    );
  }
}
