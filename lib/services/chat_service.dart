import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_message.dart';

class ChatService {
  ChatService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Stream<List<ChatMessage>> watchMessages(String bookingId) {
    return _client
        .from('booking_messages')
        .stream(primaryKey: ['id'])
        .eq('booking_id', bookingId)
        .order('created_at', ascending: false)
        .map((rows) => rows.map(ChatMessage.fromMap).toList());
  }

  Future<void> sendText(String bookingId, String text) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const ChatException('Sila log masuk semula.');
    if (text.trim().isEmpty) return;
    try {
      await _client.from('booking_messages').insert({
        'booking_id': bookingId,
        'sender_id': userId,
        'message': text.trim(),
      });
    } on PostgrestException catch (error) {
      throw ChatException(error.message);
    }
  }

  Future<void> sendImage(String bookingId, File imageFile) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const ChatException('Sila log masuk semula.');
    try {
      final ext = imageFile.path.split('.').last;
      final path = '$bookingId/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _client.storage.from('chat-images').upload(path, imageFile);
      final publicUrl = _client.storage.from('chat-images').getPublicUrl(path);
      await _client.from('booking_messages').insert({
        'booking_id': bookingId,
        'sender_id': userId,
        'image_url': publicUrl,
      });
    } on StorageException catch (error) {
      throw ChatException(error.message);
    } on PostgrestException catch (error) {
      throw ChatException(error.message);
    }
  }
}

class ChatException implements Exception {
  const ChatException(this.message);
  final String message;
}
