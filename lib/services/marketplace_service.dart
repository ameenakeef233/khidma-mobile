import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/marketplace_order.dart';
import '../models/marketplace_listing.dart';
import 'delivery_fare_service.dart';
import '../models/marketplace_delivery_checkout.dart';

class MarketplaceService {
  MarketplaceService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String _requireUser() {
    final id = _client.auth.currentUser?.id;
    if (id == null) {
      throw const MarketplaceException('Please log in again.');
    }
    return id;
  }

  void _validateListing(String name, double price, double? codFee) {
    if (name.trim().isEmpty ||
        !price.isFinite ||
        price < 0 ||
        (codFee != null && (!codFee.isFinite || codFee < 0))) {
      throw const MarketplaceException('Enter a valid listing name and price.');
    }
  }

  Stream<List<Map<String, dynamic>>> watchMyPurchasesRaw() {
    final userId = _client.auth.currentUser?.id;
    return _client
        .from('marketplace_orders')
        .stream(primaryKey: ['id'])
        .eq('buyer_id', userId ?? '')
        .order('created_at', ascending: false);
  }

  Stream<List<Map<String, dynamic>>> watchMySalesRaw() {
    final userId = _client.auth.currentUser?.id;
    return _client
        .from('marketplace_orders')
        .stream(primaryKey: ['id'])
        .eq('seller_id', userId ?? '')
        .order('created_at', ascending: false);
  }

  Future<MarketplaceListing?> getListing(String listingId) async {
    try {
      final row = await _client
          .from('marketplace_listings')
          .select()
          .eq('id', listingId)
          .single();
      return MarketplaceListing.fromMap(row);
    } catch (_) {
      return null;
    }
  }

  Stream<List<MarketplaceListing>> watchListings() {
    return _client
        .from('marketplace_listings')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((rows) => rows.map(MarketplaceListing.fromMap).toList());
  }

  Stream<List<MarketplaceListing>> watchMyListings() {
    final userId = _client.auth.currentUser?.id;
    return _client
        .from('marketplace_listings')
        .stream(primaryKey: ['id'])
        .eq('seller_id', userId ?? '')
        .order('created_at', ascending: false)
        .map((rows) => rows.map(MarketplaceListing.fromMap).toList());
  }

  Future<void> createListing({
    required String name,
    String? description,
    required double price,
    String? location,
    String? category,
    required String dealMethod,
    double? codFee,
    String? meetupInfo,
    String? pickupName,
    double? pickupLat,
    double? pickupLng,
    File? imageFile,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const MarketplaceException('Please log in again.');
    }
    _validateListing(name, price, dealMethod == 'cod' ? codFee : null);
    try {
      String? imageUrl;
      if (imageFile != null) {
        final ext = imageFile.path.split('.').last;
        final path = '$userId/${DateTime.now().millisecondsSinceEpoch}.$ext';
        await _client.storage
            .from('marketplace-images')
            .upload(path, imageFile);
        imageUrl = _client.storage
            .from('marketplace-images')
            .getPublicUrl(path);
      }

      await _client.from('marketplace_listings').insert({
        'seller_id': userId,
        'name': name,
        'description': description,
        'price': price,
        'location': location,
        'category': category,
        'deal_method': dealMethod,
        'cod_fee': dealMethod == 'cod' ? codFee : null,
        'meetup_info': dealMethod == 'meetup' ? meetupInfo : null,
        'pickup_name': dealMethod == 'delivery' ? pickupName : null,
        'pickup_lat': dealMethod == 'delivery' ? pickupLat : null,
        'pickup_lng': dealMethod == 'delivery' ? pickupLng : null,
        'image_url': imageUrl,
      });
    } on PostgrestException catch (error) {
      throw MarketplaceException(error.message);
    } on StorageException catch (error) {
      throw MarketplaceException(error.message);
    }
  }

  Future<String> getOrCreateOrder({
    required String listingId,
    required String sellerId,
    required double amount,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const MarketplaceException('Please log in again.');
    }
    if (userId == sellerId || !amount.isFinite || amount < 0) {
      throw const MarketplaceException('Invalid purchase request.');
    }
    try {
      return await _client.rpc(
        'get_or_create_marketplace_order',
        params: {'p_listing_id': listingId},
      ) as String;
    } on PostgrestException catch (error) {
      throw MarketplaceException(error.message);
    }
  }

  Stream<List<MarketplaceOrder>> watchOrdersForListing(String listingId) {
    return _client
        .from('marketplace_orders')
        .stream(primaryKey: ['id'])
        .eq('listing_id', listingId)
        .order('created_at', ascending: false)
        .map((rows) => rows.map(MarketplaceOrder.fromMap).toList());
  }

  Future<void> markOrderAsPaid(String orderId) async {
    final userId = _requireUser();
    try {
      final changed = await _client
          .from('marketplace_orders')
          .update({'payment_status': 'paid'})
          .eq('id', orderId)
          .eq('seller_id', userId)
          .eq('status', 'pending')
          .eq('payment_status', 'unpaid')
          .inFilter('deal_method', ['cod', 'meetup'])
          .select('id');
      if (changed.isEmpty) {
        throw const MarketplaceException(
          'Only an unpaid COD or meetup order can be marked paid by the seller.',
        );
      }
    } on PostgrestException catch (error) {
      throw MarketplaceException(error.message);
    }
  }

  Future<MarketplaceOrder> getOrder(String orderId) async {
    final row = await _client
        .from('marketplace_orders')
        .select()
        .eq('id', orderId)
        .single();
    return MarketplaceOrder.fromMap(row);
  }

  Future<String> confirmPurchase(String listingId, double total) async {
    _requireUser();
    if (!total.isFinite || total < 0) {
      throw const MarketplaceException('Invalid purchase total.');
    }
    try {
      return await _client.rpc(
        'confirm_marketplace_purchase',
        params: {
          'p_listing_id': listingId,
          'p_expected_total': double.parse(total.toStringAsFixed(2)),
        },
      ) as String;
    } on PostgrestException catch (error) {
      throw MarketplaceException(error.message);
    }
  }

  Future<void> setDealMethod(String orderId, String dealMethod) async {
    try {
      await _client
          .from('marketplace_orders')
          .update({'deal_method': dealMethod})
          .eq('id', orderId);
    } on PostgrestException catch (error) {
      throw MarketplaceException(error.message);
    }
  }

  Stream<MarketplaceListing?> watchListing(String listingId) {
    return _client
        .from('marketplace_listings')
        .stream(primaryKey: ['id'])
        .eq('id', listingId)
        .map(
          (rows) =>
              rows.isEmpty ? null : MarketplaceListing.fromMap(rows.first),
        );
  }

  Future<void> updateListing({
    required String listingId,
    required String name,
    String? description,
    required double price,
    String? location,
    String? category,
    required String dealMethod,
    double? codFee,
    String? meetupInfo,
    String? pickupName,
    double? pickupLat,
    double? pickupLng,
  }) async {
    final userId = _requireUser();
    _validateListing(name, price, dealMethod == 'cod' ? codFee : null);
    try {
      final rows = await _client
          .from('marketplace_listings')
          .update({
            'name': name,
            'description': description,
            'price': price,
            'location': location,
            'category': category,
            'deal_method': dealMethod,
            'cod_fee': dealMethod == 'cod' ? codFee : null,
            'meetup_info': dealMethod == 'meetup' ? meetupInfo : null,
            'pickup_name': dealMethod == 'delivery' ? pickupName : null,
            'pickup_lat': dealMethod == 'delivery' ? pickupLat : null,
            'pickup_lng': dealMethod == 'delivery' ? pickupLng : null,
          })
          .eq('id', listingId)
          .eq('seller_id', userId)
          .select('id');
      if (rows.isEmpty) {
        throw const MarketplaceException(
          'Listing unavailable or not owned by you.',
        );
      }
    } on PostgrestException catch (error) {
      throw MarketplaceException(error.message);
    }
  }

  Future<MarketplaceDeliveryCheckout?> getDeliveryCheckout(
    String listingId,
  ) async {
    final buyerId = _requireUser();
    try {
      final row = await _client
          .from('marketplace_orders')
          .select(
            'id, amount, status, payment_status, delivery_request_id, '
            'delivery_requests(id, rider_id, status, fare)',
          )
          .eq('listing_id', listingId)
          .eq('buyer_id', buyerId)
          .eq('deal_method', 'delivery')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (row == null) return null;
      final delivery = row['delivery_requests'] as Map<String, dynamic>?;
      final itemAmount = (row['amount'] as num?)?.toDouble();
      final deliveryFee = (delivery?['fare'] as num?)?.toDouble();
      if (delivery == null ||
          delivery['rider_id'] != buyerId ||
          delivery['id'] != row['delivery_request_id'] ||
          itemAmount == null ||
          !itemAmount.isFinite ||
          itemAmount < 0 ||
          deliveryFee == null ||
          !deliveryFee.isFinite ||
          deliveryFee < 0) {
        throw const MarketplaceException(
          'Unable to recover the existing delivery order.',
        );
      }
      return MarketplaceDeliveryCheckout(
        orderId: row['id'] as String,
        deliveryRequestId: row['delivery_request_id'] as String,
        total: double.parse((itemAmount + deliveryFee).toStringAsFixed(2)),
        awaitingPayment:
            row['status'] == 'pending' &&
            row['payment_status'] == 'unpaid' &&
            delivery['status'] == 'pending_payment',
      );
    } on PostgrestException catch (error) {
      throw MarketplaceException(error.message);
    }
  }

  Future<Map<String, String>> createDeliveryOrder({
    required MarketplaceListing listing,
    required String destinationName,
    required double destinationLat,
    required double destinationLng,
    required double distanceKm,
    required double deliveryFare,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const MarketplaceException('Please log in again.');
    }
    if (listing.sellerId == userId ||
        listing.status != 'available' ||
        listing.pickupLat == null ||
        listing.pickupLng == null ||
        !listing.pickupLat!.isFinite ||
        !listing.pickupLng!.isFinite ||
        listing.pickupLat!.abs() > 90 ||
        listing.pickupLng!.abs() > 180 ||
        !destinationLat.isFinite ||
        !destinationLng.isFinite ||
        destinationLat.abs() > 90 ||
        destinationLng.abs() > 180 ||
        !distanceKm.isFinite ||
        distanceKm < 0 ||
        !deliveryFare.isFinite ||
        deliveryFare < 0 ||
        destinationName.trim().isEmpty ||
        !listing.price.isFinite ||
        listing.price < 0 ||
        deliveryFare != DeliveryFareService.deliveryFee(distanceKm)) {
      throw const MarketplaceException('Invalid delivery order or location.');
    }
    try {
      final result = await _client.rpc(
        'create_marketplace_delivery_order',
        params: {
          'p_listing_id': listing.id,
          'p_destination_name': destinationName,
          'p_destination_lat': destinationLat,
          'p_destination_lng': destinationLng,
          'p_distance_km': distanceKm,
          'p_fare': deliveryFare,
          'p_expected_price': listing.price,
        },
      ) as Map<String, dynamic>;
      return {
        'orderId': result['orderId'] as String,
        'deliveryRequestId': result['deliveryRequestId'] as String,
      };
    } on PostgrestException catch (error) {
      throw MarketplaceException(error.message);
    }
  }

  Future<void> deleteListing(String listingId) async {
    final userId = _requireUser();
    try {
      final rows = await _client
          .from('marketplace_listings')
          .delete()
          .eq('id', listingId)
          .eq('seller_id', userId)
          .select('id');
      if (rows.isEmpty) {
        throw const MarketplaceException(
          'Listing unavailable or not owned by you.',
        );
      }
    } on PostgrestException catch (error) {
      if (error.code == '23503') {
        throw const MarketplaceException(
          'This listing has order history and cannot be deleted. Mark it as sold instead.',
        );
      }
      throw MarketplaceException(error.message);
    }
  }

  Stream<int> watchLikeCount(String listingId) {
    return _client
        .from('marketplace_likes')
        .stream(primaryKey: ['id'])
        .eq('listing_id', listingId)
        .map((rows) => rows.length);
  }

  Stream<bool> watchIsLikedByMe(String listingId) {
    final userId = _client.auth.currentUser?.id;
    return _client
        .from('marketplace_likes')
        .stream(primaryKey: ['id'])
        .eq('listing_id', listingId)
        .map((rows) => rows.any((r) => r['user_id'] == userId));
  }

  /// Idempotent like state update, safe for repeated taps.
  Future<void> setLiked(String listingId, bool shouldLike) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      if (shouldLike) {
        final existing = await _client
            .from('marketplace_likes')
            .select('id')
            .eq('listing_id', listingId)
            .eq('user_id', userId);
        if ((existing as List).isEmpty) {
          await _client.from('marketplace_likes').insert({
            'listing_id': listingId,
            'user_id': userId,
          });
        }
      } else {
        await _client
            .from('marketplace_likes')
            .delete()
            .eq('listing_id', listingId)
            .eq('user_id', userId);
      }
    } on PostgrestException catch (error) {
      if (shouldLike && error.code == '23505') return;
      throw MarketplaceException(error.message);
    }
  }

  Future<void> toggleLike(String listingId, bool currentlyLiked) =>
      setLiked(listingId, !currentlyLiked);

  Future<List<MarketplaceListing>> getMyWishlist() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];
    final likeRows = await _client
        .from('marketplace_likes')
        .select('listing_id')
        .eq('user_id', userId);
    final listingIds = (likeRows as List)
        .map((r) => r['listing_id'] as String)
        .toList();
    if (listingIds.isEmpty) return [];
    final listingRows = await _client
        .from('marketplace_listings')
        .select()
        .inFilter('id', listingIds);
    return (listingRows as List)
        .map((r) => MarketplaceListing.fromMap(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> markAsSold(String listingId) async {
    final userId = _requireUser();
    try {
      final rows = await _client
          .from('marketplace_listings')
          .update({'status': 'sold'})
          .eq('id', listingId)
          .eq('seller_id', userId)
          .select('id');
      if (rows.isEmpty) {
        throw const MarketplaceException(
          'Listing unavailable or not owned by you.',
        );
      }
    } on PostgrestException catch (error) {
      throw MarketplaceException(error.message);
    }
  }
}

class MarketplaceException implements Exception {
  const MarketplaceException(this.message);
  final String message;
}
