import 'dart:io';

import 'package:flutter/material.dart';

import '../services/carpool_chat_service.dart';
import '../widgets/chat_thread.dart';

class CarpoolChatPage extends StatefulWidget {
  const CarpoolChatPage({
    super.key,
    required this.bookingId,
    required this.otherPartyName,
  });

  final String bookingId;
  final String otherPartyName;

  @override
  State<CarpoolChatPage> createState() => _CarpoolChatPageState();
}

class _CarpoolChatPageState extends State<CarpoolChatPage> {
  final _service = CarpoolChatService();
  late final Stream<List<ChatItem>> _stream = _service
      .watchMessages(widget.bookingId)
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
      onSendText: (t) => _service.sendText(widget.bookingId, t),
      onSendImage: (File f) => _service.sendImage(widget.bookingId, f),
    );
  }
}