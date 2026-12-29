import 'app_mode_service.dart';
import 'social_service.dart';
import 'campus_service.dart';

import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/delivery_request.dart';
import '../models/campus_pickup_area.dart';

class DeliveryService {
  DeliveryService({SupabaseClient? client, CampusService? updates})
    : _client = client ?? Supabase.instance.client,
      _updates =
          updates ?? CampusService(client: client ?? Supabase.instance.client);

  final SupabaseClient _client;
  final CampusService _updates;
  String? get currentUserId => _client.auth.currentUser?.id;

  Future<CampusPickupArea?> pickupArea() async {
    final row = await _client
        .from('campus_delivery_area')
        .select()
        .eq('id', true)
        .maybeSingle();
    return row == null ? null : CampusPickupArea.fromMap(row);
  }

  Future<String> createRequest({
    required String pickupName,
    required double pickupLat,
    required double pickupLng,
    required String destinationName,
    String? destinationRemark,
    required double destinationLat,
    required double destinationLng,
    required String category,
    required String instructions,
    required double distanceKm,
    required double fare,
    double? itemBudget,
    String? pickupScope,
    String? pickupPlaceId,
    List<String> foodItems = const [],
  }) async {
    if (AppModeService.modeFor(_client) == AppMode.driver) {
      throw const DeliveryException(AppModeService.normalMessage);
    }
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const DeliveryException('Please log in again.');
    }
    if ((destinationRemark?.trim().length ?? 0) > 300) {
      throw const DeliveryException(
        'Keep the destination remark within 300 characters.',
      );
    }
    try {
      final response = await _client
          .from('delivery_requests')
          .insert({
            'rider_id': userId,
            'pickup_name': pickupName,
            'pickup_lat': pickupLat,
            'pickup_lng': pickupLng,
            'destination_name': destinationName,
            if (destinationRemark?.trim().isNotEmpty == true)
              'destination_remark': destinationRemark!.trim(),
            'destination_lat': destinationLat,
            'destination_lng': destinationLng,
            'category': category,
            'instructions': instructions,
            'distance_km': distanceKm,
            'fare': fare,
            'item_budget': itemBudget,
            'pickup_scope': ?pickupScope,
            'pickup_place_id': ?pickupPlaceId,
            if (foodItems.isNotEmpty) 'food_items': foodItems,
          })
          .select('id')
          .single();
      return response['id'] as String;
    } on PostgrestException catch (error) {
      throw DeliveryException(error.message);
    }
  }

  Stream<DeliveryRequest?> watchRequest(String requestId) {
    // Reuse authenticated, serialized reads with realtime invalidation and the
    // existing polling fallback when a realtime transport is unavailable.
    return _updates.watch(() async {
      final row = await _client
          .from('delivery_requests')
          .select()
          .eq('id', requestId)
          .maybeSingle();
      return row == null ? null : DeliveryRequest.fromMap(row);
    });
  }

  Stream<List<DeliveryRequest>> watchAvailableRequests() {
    final userId = currentUserId;
    return _updates.watch(() async {
      final rows = await _client
          .from('delivery_requests')
          .select()
          .eq('status', 'finding_driver')
          .isFilter('driver_id', null)
          .neq('rider_id', userId ?? '')
          .order('created_at');
      final ranks = CampusService.enabled
          ? await SocialService(
              client: _client,
            ).ranks(rows.map((r) => r['rider_id'] as String), role: 'customer')
          : <String, dynamic>{};
      final requests = rows
          .map(
            (r) => DeliveryRequest.fromMap({
              ...r,
              'rider_reputation': ranks[r['rider_id']],
            }),
          )
          .toList();
      if (CampusService.enabled)
        requests.sort(
          (a, b) => compareReputation(a.riderReputation, b.riderReputation),
        );
      return requests;
    });
  }

  Stream<List<DeliveryRequest>> watchMyRequestsAsRider() {
    final userId = currentUserId;
    return _updates.watch(() async {
      final rows = await _client
          .from('delivery_requests')
          .select()
          .eq('rider_id', userId ?? '')
          .order('created_at', ascending: false);
      return rows.map(DeliveryRequest.fromMap).toList();
    });
  }

  Stream<List<DeliveryRequest>> watchMyAcceptedRequests() {
    final userId = _client.auth.currentUser?.id;
    return _updates.watch(() async {
      final rows = await _client
          .from('delivery_requests')
          .select()
          .eq('driver_id', userId ?? '')
          .order('created_at', ascending: false);
      return rows.map(DeliveryRequest.fromMap).toList();
    });
  }

  Future<void> acceptRequest(String requestId, {String? vehicleId}) async {
    if (AppModeService.modeFor(_client) == AppMode.normal) {
      throw const DeliveryException(AppModeService.driverMessage);
    }
    final driverId = _client.auth.currentUser?.id;
    if (driverId == null) {
      throw const DeliveryException('Please log in again.');
    }
    try {
      final result = await _client
          .from('delivery_requests')
          .update({
            'driver_id': driverId,
            'status': 'accepted',
            'vehicle_selection_id': ?vehicleId,
          })
          .eq('id', requestId)
          .eq('status', 'finding_driver')
          .neq('rider_id', driverId)
          .select();
      if (result.isEmpty) {
        throw const DeliveryException(
          'This request is no longer available to you.',
        );
      }
    } on PostgrestException catch (e) {
      throw DeliveryException(e.message);
    }
  }

  Future<void> cancelRequest(String requestId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const DeliveryException('Please sign in again.');
    try {
      final changed = await _client
          .from('delivery_requests')
          .update({'status': 'cancelled'})
          .eq('id', requestId)
          .or('rider_id.eq.$uid,driver_id.eq.$uid')
          .inFilter('status', ['finding_driver', 'accepted'])
          .select('id');
      if (changed.isEmpty) {
        throw const DeliveryException(
          'This request can no longer be cancelled.',
        );
      }
    } on PostgrestException catch (error) {
      throw DeliveryException(error.message);
    }
  }

  Future<void> markAsPaid(String requestId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const DeliveryException('Please sign in again.');
    try {
      final changed = await _client
          .from('delivery_requests')
          .update({'payment_status': 'paid', 'payment_method': 'cash'})
          .eq('id', requestId)
          .eq('driver_id', uid)
          .eq('payment_status', 'unpaid')
          .inFilter('status', [
            'accepted',
            'purchased',
            'in_progress',
            'completed',
          ])
          .select('id');
      if (changed.isEmpty) {
        throw const DeliveryException(
          'This delivery is not eligible for cash payment confirmation.',
        );
      }
    } on PostgrestException catch (error) {
      throw DeliveryException(error.message);
    }
  }

  static bool requiresPurchase(String category) =>
      category == 'food' || category == 'essentials';

  Future<String> uploadReceipt(File file) async {
    if (AppModeService.modeFor(_client) == AppMode.normal) {
      throw const DeliveryException(AppModeService.driverMessage);
    }
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const DeliveryException('Please log in again.');
    try {
      final ext = file.path.split('.').last;
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _client.storage.from('receipts').upload(path, file);
      return _client.storage.from('receipts').getPublicUrl(path);
    } on StorageException catch (e) {
      throw DeliveryException(e.message);
    }
  }

  Future<void> _move(
    String id, {
    required List<String> from,
    required String to,
    required String error,
    String? asColumn, // 'driver_id' atau 'rider_id'
    Map<String, dynamic> extra = const {},
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const DeliveryException('Please sign in again.');
    if (asColumn == 'driver_id' &&
        AppModeService.modeFor(_client) != AppMode.driver) {
      throw const DeliveryException(AppModeService.driverMessage);
    }
    try {
      var q = _client
          .from('delivery_requests')
          .update({'status': to, ...extra})
          .eq('id', id)
          .inFilter('status', from);
      if (asColumn != null) q = q.eq(asColumn, uid);
      final res = await q.select();
      if (res.isEmpty) throw DeliveryException(error);
    } on PostgrestException catch (e) {
      throw DeliveryException(e.message);
    }
  }

  /// Runner masukkan harga sebenar + resit
  Future<void> submitPurchase(
    String id, {
    required double itemCost,
    required String receiptUrl,
  }) async {
    if (AppModeService.modeFor(_client) == AppMode.normal) {
      throw const DeliveryException(AppModeService.driverMessage);
    }
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const DeliveryException('Please sign in again.');
    if (!itemCost.isFinite || itemCost < 0 || receiptUrl.trim().isEmpty) {
      throw const DeliveryException('Enter a valid item cost and receipt.');
    }
    final row = await _client
        .from('delivery_requests')
        .select('item_budget')
        .eq('id', id)
        .eq('driver_id', uid)
        .eq('status', 'accepted')
        .inFilter('category', ['food', 'essentials'])
        .single();
    final budget = (row['item_budget'] as num?)?.toDouble();
    final over = budget != null && itemCost > budget;
    await _move(
      id,
      from: ['accepted'],
      to: over ? 'awaiting_approval' : 'purchased',
      error: 'Could not save the purchase.',
      asColumn: 'driver_id',
      extra: {'item_cost': itemCost, 'receipt_url': receiptUrl},
    );
  }

  Future<void> approvePurchase(String id) => _move(
    id,
    from: ['awaiting_approval'],
    to: 'purchased',
    error: 'Could not approve.',
    asColumn: 'rider_id',
  );

  Future<void> declinePurchase(String id) => _move(
    id,
    from: ['awaiting_approval'],
    to: 'cancelled',
    error: 'Could not decline.',
    asColumn: 'rider_id',
  );

  Future<void> startDelivery(String id, String category) => _move(
    id,
    from: requiresPurchase(category) ? ['purchased'] : ['accepted'],
    to: 'in_progress',
    error: 'Could not start delivery.',
    asColumn: 'driver_id',
  );

  Future<void> completeDelivery(String id) => _move(
    id,
    from: ['in_progress'],
    to: 'completed',
    error: 'Could not complete delivery.',
    asColumn: 'driver_id',
  );
}

class DeliveryException implements Exception {
  const DeliveryException(this.message);
  final String message;
}
