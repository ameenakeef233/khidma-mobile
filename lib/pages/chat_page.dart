import 'dart:io';

import 'package:flutter/material.dart';

import '../services/chat_service.dart';
import '../widgets/chat_thread.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.bookingId,
    required this.otherPartyName,
  });

  final String bookingId;
  final String otherPartyName;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _service = ChatService();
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