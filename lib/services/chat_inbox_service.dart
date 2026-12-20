import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/unified_conversation.dart';

/// Compatibility adapter for consumers of the old inbox service.
/// A conversation is a person, never a booking without messages.
class ChatInboxService {
  ChatInboxService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;

  Future<List<UnifiedConversation>> getConversations() async {
    if (_client.auth.currentUser == null) return [];
    final rows = await _client.rpc('campus_conversations');
    return (rows as List)
        .where((row) => row['peer_id'] != null)
        .map(
          (row) => UnifiedConversation(
            conversationId: row['peer_id'] as String,
            sourceType: 'person',
            otherPartyId: row['peer_id'] as String,
            otherPartyName: row['title'] as String?,
            lastMessage: row['preview'] as String?,
            lastMessageAt: DateTime.tryParse('${row['time']}'),
          ),
        )
        .toList();
  }
}
