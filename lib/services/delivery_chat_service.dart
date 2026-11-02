import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/delivery_message.dart';

class DeliveryChatService {
  DeliveryChatService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Stream<List<DeliveryMessage>> watchMessages(String requestId) {
    return _client
        .from('delivery_messages')
        .stream(primaryKey: ['id'])
        .eq('request_id', requestId)
        .order('created_at')
        .map((rows) => rows.map(DeliveryMessage.fromMap).toList());
  }

  Future<void> sendText(String requestId, String text) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const DeliveryChatException('Sila log masuk semula.');
    }
    if (text.trim().isEmpty) return;
    try {
      await _client.from('delivery_messages').insert({
        'request_id': requestId,
        'sender_id': userId,
        'message': text.trim(),
      });
    } on PostgrestException catch (error) {
      throw DeliveryChatException(error.message);
    }
  }

  Future<void> sendImage(String requestId, File imageFile) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const DeliveryChatException('Sila log masuk semula.');
    }
    try {
      final ext = imageFile.path.split('.').last;
      final path =
          'delivery_$requestId/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _client.storage.from('chat-images').upload(path, imageFile);
      final publicUrl = _client.storage.from('chat-images').getPublicUrl(path);
      await _client.from('delivery_messages').insert({
        'request_id': requestId,
        'sender_id': userId,
        'image_url': publicUrl,
      });
    } on StorageException catch (error) {
      throw DeliveryChatException(error.message);
    } on PostgrestException catch (error) {
      throw DeliveryChatException(error.message);
    }
  }
}

class DeliveryChatException implements Exception {
  const DeliveryChatException(this.message);
  final String message;
}