import 'package:flutter/material.dart';

import '../models/service_chat_context.dart';
import '../services/campus_service.dart';
import 'community_page.dart';

/// Service entry points resolve the actual participant, then open their one thread.
class ServiceConversationPage extends StatefulWidget {
  const ServiceConversationPage({
    super.key,
    required this.kind,
    required this.id,
    this.service,
  });
  final String kind, id;
  final CampusService? service;
  @override
  State<ServiceConversationPage> createState() =>
      _ServiceConversationPageState();
}

class _ServiceConversationPageState extends State<ServiceConversationPage> {
  late final service = widget.service ?? CampusService();
  late Future<ServiceChatContext> details = service.chatContext(
    widget.kind,
    widget.id,
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<ServiceChatContext>(
    future: details,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        final entry = snapshot.data!;
        return CampusConversationPage(
          service: service,
          peerId: entry.peerId,
          title: entry.peerName ?? 'Conversation',
          initialContext: entry,
        );
      }
      return Scaffold(
        appBar: AppBar(title: const Text('Chat'), centerTitle: true),
        body: Center(
          child: snapshot.hasError
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'This chat could not be opened. Check that the service is still assigned to this person.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => setState(() {
                          details = service.chatContext(widget.kind, widget.id);
                        }),
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                )
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}
