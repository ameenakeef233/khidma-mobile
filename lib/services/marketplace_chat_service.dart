import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/marketplace_message.dart';

class MarketplaceChatService {
  MarketplaceChatService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Stream<List<MarketplaceMessage>> watchMessages(String orderId) {
    return _client
        .from('marketplace_messages')
        .stream(primaryKey: ['id'])
        .eq('order_id', orderId)
        .order('created_at')
        .map((rows) => rows.map(MarketplaceMessage.fromMap).toList());
  }

  Future<void> sendText(String orderId, String text) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const MarketplaceChatException('Sila log masuk semula.');
    }
    if (text.trim().isEmpty) return;
    try {
      await _client.from('marketplace_messages').insert({
        'order_id': orderId,
        'sender_id': userId,
        'message': text.trim(),
      });
    } on PostgrestException catch (error) {
      throw MarketplaceChatException(error.message);
    }
  }

  Future<void> sendImage(String orderId, File imageFile) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const MarketplaceChatException('Sila log masuk semula.');
    }
    try {
      final ext = imageFile.path.split('.').last;
      final path =
          'market_$orderId/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _client.storage.from('chat-images').upload(path, imageFile);
      final publicUrl = _client.storage.from('chat-images').getPublicUrl(path);
      await _client.from('marketplace_messages').insert({
        'order_id': orderId,
        'sender_id': userId,
        'image_url': publicUrl,
      });
    } on StorageException catch (error) {
      throw MarketplaceChatException(error.message);
    } on PostgrestException catch (error) {
      throw MarketplaceChatException(error.message);
    }
  }
}

class MarketplaceChatException implements Exception {
  const MarketplaceChatException(this.message);
  final String message;
}