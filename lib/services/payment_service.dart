import 'package:supabase_flutter/supabase_flutter.dart';

class PaymentService {
  PaymentService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Reloads the stored quote so delivery history cannot pay only the runner
  /// fee for a Marketplace purchase or reuse stale screen amounts.
  Future<String> createDeliveryPaymentUrl(String requestId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const PaymentException('Please log in again.');
    }
    try {
      final request = await _client
          .from('delivery_requests')
          .select('id, rider_id, status, payment_status, fare, item_cost')
          .eq('id', requestId)
          .eq('rider_id', userId)
          .single();
      if (request['payment_status'] != 'unpaid' ||
          ['cancelled', 'rejected'].contains(request['status'])) {
        throw const PaymentException('This delivery is not awaiting payment.');
      }
      final order = await _client
          .from('marketplace_orders')
          .select('id, buyer_id, amount, status, payment_status')
          .eq('delivery_request_id', requestId)
          .eq('buyer_id', userId)
          .maybeSingle();
      final fare = (request['fare'] as num?)?.toDouble();
      if (fare == null || !fare.isFinite || fare < 0) {
        throw const PaymentException('Invalid delivery payment amount.');
      }
      if (order != null) {
        final amount = (order['amount'] as num?)?.toDouble();
        if (order['payment_status'] != 'unpaid' ||
            order['status'] != 'pending' ||
            amount == null ||
            !amount.isFinite ||
            amount < 0) {
          throw const PaymentException('This order is not awaiting payment.');
        }
        return await createPaymentUrl(
          bookingId: 'market:${order['id']}',
          fare: fare + amount,
        );
      }
      if (request['status'] == 'pending_payment') {
        throw const PaymentException(
          'Unable to recover the linked Marketplace order.',
        );
      }
      final itemCost = (request['item_cost'] as num?)?.toDouble() ?? 0;
      if (!itemCost.isFinite || itemCost < 0) {
        throw const PaymentException('Invalid item cost.');
      }
      return await createPaymentUrl(
        bookingId: 'delivery:$requestId',
        fare: fare + itemCost,
      );
    } on PostgrestException catch (error) {
      throw PaymentException(error.message);
    }
  }

  Future<String> createTransportPaymentUrl(String bookingId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const PaymentException('Please log in again.');
    }
    try {
      final booking = await _client
          .from('transport_bookings')
          .select('id, rider_id, status, payment_status, fare')
          .eq('id', bookingId)
          .eq('rider_id', userId)
          .single();
      final fare = (booking['fare'] as num?)?.toDouble();
      if (booking['payment_status'] != 'unpaid' ||
          ['cancelled', 'rejected'].contains(booking['status']) ||
          fare == null ||
          !fare.isFinite ||
          fare <= 0) {
        throw const PaymentException('This booking is not awaiting payment.');
      }
      return await createPaymentUrl(bookingId: bookingId, fare: fare);
    } on PostgrestException catch (error) {
      throw PaymentException(error.message);
    }
  }

  Future<String> createCarpoolPaymentUrl(String bookingId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const PaymentException('Please log in again.');
    }
    try {
      final booking = await _client
          .from('carpool_bookings')
          .select(
            'id, rider_id, status, payment_status, seats_requested, '
            'carpool_rides(price_per_seat, status)',
          )
          .eq('id', bookingId)
          .eq('rider_id', userId)
          .single();
      final ride = booking['carpool_rides'] as Map<String, dynamic>?;
      final seats = (booking['seats_requested'] as num?)?.toInt();
      final price = (ride?['price_per_seat'] as num?)?.toDouble();
      final total = seats != null && price != null ? seats * price : double.nan;
      if (booking['payment_status'] != 'unpaid' ||
          !['accepted', 'completed'].contains(booking['status']) ||
          ride?['status'] == 'cancelled' ||
          seats == null ||
          seats <= 0 ||
          price == null ||
          !price.isFinite ||
          price <= 0 ||
          !total.isFinite ||
          total <= 0) {
        throw const PaymentException(
          'This carpool booking is not awaiting payment.',
        );
      }
      return await createPaymentUrl(
        bookingId: 'carpool:$bookingId',
        fare: total,
      );
    } on PostgrestException catch (error) {
      throw PaymentException(error.message);
    }
  }

  Future<String> createPaymentUrl({
    required String bookingId,
    required double fare,
  }) async {
    if (!fare.isFinite || fare <= 0 || bookingId.trim().isEmpty) {
      throw const PaymentException('Invalid payment details.');
    }
    try {
      if (bookingId.startsWith('market:')) {
        final buyerId = _client.auth.currentUser?.id;
        if (buyerId == null) {
          throw const PaymentException('Please log in again.');
        }
        final order = await _client
            .from('marketplace_orders')
            .select('deal_method')
            .eq('id', bookingId.substring('market:'.length))
            .eq('buyer_id', buyerId)
            .maybeSingle();
        if (order == null || order['deal_method'] == 'meetup') {
          throw const PaymentException(
            'Online payment is not available for meetup orders.',
          );
        }
      }
      final response = await _client.functions.invoke(
        'create-payment',
        body: {'bookingId': bookingId, 'fare': fare},
      );
      final data = response.data as Map<String, dynamic>?;
      final url = data?['paymentUrl'] as String?;
      if (url == null) {
        throw const PaymentException('Unable to create payment link.');
      }
      return url;
    } on FunctionException catch (error) {
      throw PaymentException(error.reasonPhrase ?? 'Payment error.');
    } on PostgrestException catch (error) {
      throw PaymentException(error.message);
    }
  }
}

class PaymentException implements Exception {
  const PaymentException(this.message);
  final String message;
}
