import 'package:supabase_flutter/supabase_flutter.dart';

class SosService {
  SosService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<void> triggerSos({
    required String referenceType,
    required String referenceId,
    double? lat,
    double? lng,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await _client.from('sos_alerts').insert({
        'triggered_by': userId,
        'reference_type': referenceType,
        'reference_id': referenceId,
        'lat': lat,
        'lng': lng,
      });
    } catch (_) {
      // best-effort log — tak block SOS call walaupun DB gagal
    }
  }
}