import 'package:supabase_flutter/supabase_flutter.dart';

class EmailNotificationService {
  EmailNotificationService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<void> send({
    required String to,
    required String subject,
    required String html,
  }) async {
    try {
      await _client.functions.invoke(
        'send-notification-email',
        body: {'to': to, 'subject': subject, 'html': html},
      );
    } catch (_) {
      // Best-effort — jangan block main flow kalau email gagal hantar
    }
  }
}