import 'dart:io';

import 'package:flutter/material.dart';

import '../services/delivery_chat_service.dart';
import '../widgets/chat_thread.dart';

class DeliveryChatPage extends StatefulWidget {
  const DeliveryChatPage({
    super.key,
    required this.requestId,
    required this.otherPartyName,
  });

  final String requestId;
  final String otherPartyName;

  @override
  State<DeliveryChatPage> createState() => _DeliveryChatPageState();
}

class _DeliveryChatPageState extends State<DeliveryChatPage> {
  final _service = DeliveryChatService();
  late final Stream<List<ChatItem>> _stream = _service
      .watchMessages(widget.requestId)
      .map(
        (list) => list
            .map(
              (m) => ChatItem(
                senderId: m.senderId,
                text: m.message,
                imageUrl: m.imageUrl,
              ),
            )
            .toList(),
      );

  @override
  Widget build(BuildContext context) {
    return ChatThread(
      title: 'Chat with ${widget.otherPartyName}',
      stream: _stream,
      onSendText: (t) => _service.sendText(widget.requestId, t),
      onSendImage: (File f) => _service.sendImage(widget.requestId, f),
    );
  }
}