import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/carpool_message.dart';

class CarpoolChatService {
  CarpoolChatService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Stream<List<CarpoolMessage>> watchMessages(String bookingId) {
    return _client
        .from('carpool_messages')
        .stream(primaryKey: ['id'])
        .eq('booking_id', bookingId)
        .order('created_at')
        .map((rows) => rows.map(CarpoolMessage.fromMap).toList());
  }

  Future<void> sendText(String bookingId, String text) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const CarpoolChatException('Sila log masuk semula.');
    }
    if (text.trim().isEmpty) return;
    try {
      await _client.from('carpool_messages').insert({
        'booking_id': bookingId,
        'sender_id': userId,
        'message': text.trim(),
      });
    } on PostgrestException catch (error) {
      throw CarpoolChatException(error.message);
    }
  }

  Future<void> sendImage(String bookingId, File imageFile) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const CarpoolChatException('Sila log masuk semula.');
    }
    try {
      final ext = imageFile.path.split('.').last;
      final path =
          'carpool_$bookingId/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _client.storage.from('chat-images').upload(path, imageFile);
      final publicUrl = _client.storage.from('chat-images').getPublicUrl(path);
      await _client.from('carpool_messages').insert({
        'booking_id': bookingId,
        'sender_id': userId,
        'image_url': publicUrl,
      });
    } on StorageException catch (error) {
      throw CarpoolChatException(error.message);
    } on PostgrestException catch (error) {
      throw CarpoolChatException(error.message);
    }
  }
}

class CarpoolChatException implements Exception {
  const CarpoolChatException(this.message);
  final String message;
}