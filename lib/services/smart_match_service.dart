import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/popular_destination.dart';
import '../models/smart_match_result.dart';

class SmartMatchService {
  SmartMatchService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<PopularDestination>> getPopularDestinations() async {
    final rows = await _client.from('popular_destinations').select();
    return (rows as List)
        .map((r) => PopularDestination.fromMap(r as Map<String, dynamic>))
        .toList();
  }

  Future<SmartMatchResult> findMatch({
    required double pickupLat,
    required double pickupLng,
    required double destinationLat,
    required double destinationLng,
    required double soloFare,
    required int soloEtaMinutes,
  }) async {
    final response = await _client.functions.invoke(
      'smart-match',
      body: {
        'pickupLat': pickupLat,
        'pickupLng': pickupLng,
        'destinationLat': destinationLat,
        'destinationLng': destinationLng,
        'soloFare': soloFare,
        'soloEtaMinutes': soloEtaMinutes,
      },
    );
    final data = response.data as Map<String, dynamic>? ?? {};
    return SmartMatchResult.fromMap(data);
  }
}