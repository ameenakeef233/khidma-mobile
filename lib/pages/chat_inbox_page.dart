import 'package:flutter/material.dart';

import '../models/unified_conversation.dart';
import '../services/chat_inbox_service.dart';
import '../services/profile_service.dart';
import '../widgets/khidma_design.dart';
import 'carpool_chat_page.dart';
import 'chat_page.dart';
import 'marketplace_chat_page.dart';

class ChatInboxPage extends StatefulWidget {
  const ChatInboxPage({super.key});

  @override
  State<ChatInboxPage> createState() => _ChatInboxPageState();
}

class _ChatInboxPageState extends State<ChatInboxPage> {
  final _chatInboxService = ChatInboxService();
  final _profileService = ProfileService();
  late Future<List<UnifiedConversation>> _future;

  @override
  void initState() {
    super.initState();
    _future = _chatInboxService.getConversations();
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _chatInboxService.getConversations();
    });
    await _future;
  }

  String _sourceLabel(String type) {
    switch (type) {
      case 'marketplace':
        return 'Marketplace';
      case 'carpool':
        return 'Carpool';
      default:
        return 'Transport';
    }
  }

  IconData _sourceIcon(String type) {
    switch (type) {
      case 'marketplace':
        return Icons.storefront_outlined;
      case 'carpool':
        return Icons.people_alt_outlined;
      default:
        return Icons.directions_car_outlined;
    }
  }

  void _openChat(
    BuildContext context,
    UnifiedConversation conversation,
    String otherPartyName,
  ) {
    Widget page;
    switch (conversation.sourceType) {
      case 'marketplace':
        page = MarketplaceChatPage(
          orderId: conversation.conversationId,
          otherPartyName: otherPartyName,
        );
        break;
      case 'carpool':
        page = CarpoolChatPage(
          bookingId: conversation.conversationId,
          otherPartyName: otherPartyName,
        );
        break;
      default:
        page = ChatPage(
          bookingId: conversation.conversationId,
          otherPartyName: otherPartyName,
        );
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chats')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<UnifiedConversation>>(
          future: _future,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final conversations = snapshot.data!;
            if (conversations.isEmpty) {
              return ListView(
                children: const [
                  Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: Text('Tiada chat lagi.')),
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: conversations.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final conversation = conversations[index];
                return FutureBuilder<ProfileInfo?>(
                  future: conversation.otherPartyId == null
                      ? Future.value(null)
                      : _profileService.getProfile(conversation.otherPartyId!),
                  builder: (context, profileSnapshot) {
                    final otherPartyName = profileSnapshot.data?.name ?? '...';
                    return Container(
                      decoration: BoxDecoration(
                        color: KhidmaColors.card,
                        borderRadius: KhidmaLayout.smallRadius,
                        boxShadow: KhidmaLayout.cardShadow,
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: KhidmaColors.softGreen,
                          child: Icon(
                            _sourceIcon(conversation.sourceType),
                            color: KhidmaColors.primary,
                          ),
                        ),
                        title: Text(
                          otherPartyName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          conversation.lastMessage ??
                              '(${_sourceLabel(conversation.sourceType)}) Belum ada mesej',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text(
                          _sourceLabel(conversation.sourceType),
                          style: TextStyle(
                            fontSize: 11,
                            color: KhidmaColors.mutedInk,
                          ),
                        ),
                        onTap: () =>
                            _openChat(context, conversation, otherPartyName),
                      ),
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}