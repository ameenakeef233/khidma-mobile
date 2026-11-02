import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/unified_conversation.dart';

class ChatInboxService {
  ChatInboxService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<UnifiedConversation>> getConversations() async {
    final rows = await _client
        .from('unified_conversations')
        .select()
        .order('last_message_at', ascending: false, nullsFirst: false);
    return (rows as List)
        .map(
          (row) => UnifiedConversation.fromMap(row as Map<String, dynamic>),
        )
        .toList();
  }
}