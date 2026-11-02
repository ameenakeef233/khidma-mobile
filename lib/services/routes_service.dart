import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/route_result.dart';
import '../models/selected_location.dart';

class RoutesService {
  RoutesService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<RouteResult> computeRoute({
    required SelectedLocation pickup,
    required SelectedLocation destination,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'compute-route',
        body: {
          'origin': {
            'latitude': pickup.latitude,
            'longitude': pickup.longitude,
          },
          'destination': {
            'latitude': destination.latitude,
            'longitude': destination.longitude,
          },
        },
      );
      final data = response.data as Map<String, dynamic>?;
      if (data == null) {
        throw const RoutesException('Route response tidak sah.');
      }
      return RouteResult(
        distanceKm: (data['distanceKm'] as num).toDouble(),
        duration: data['duration'] as String?,
        encodedPolyline: data['encodedPolyline'] as String? ?? '',
      );
    } on FunctionException catch (error) {
      throw RoutesException(
        error.reasonPhrase ?? 'Tidak dapat mencari laluan sekarang.',
      );
    } on RoutesException {
      rethrow;
    } catch (_) {
      throw const RoutesException('Tidak dapat mencari laluan sekarang.');
    }
  }
}

class RoutesException implements Exception {
  const RoutesException(this.message);
  final String message;
}
