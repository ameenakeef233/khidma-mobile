import '../models/payment_quote.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

class PaymentService {
  PaymentService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Reloads the stored quote so delivery history cannot pay only the runner
  /// fee for a Marketplace purchase or reuse stale screen amounts.
  Future<PaymentQuote> getDeliveryQuote(String requestId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const PaymentException('Please log in again.');
    }
    try {
      final request = await _client
          .from('delivery_requests')
          .select(
            'id, rider_id, status, payment_status, fare, item_cost, pickup_name, destination_name, category, instructions',
          )
          .eq('id', requestId)
          .eq('rider_id', userId)
          .single();
      if (request['payment_status'] != 'unpaid' ||
          ['cancelled', 'rejected'].contains(request['status'])) {
        throw const PaymentException('This delivery is not awaiting payment.');
      }
      final order = await _client
          .from('marketplace_orders')
          .select(
            'id, buyer_id, amount, status, payment_status, marketplace_listings(name)',
          )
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
        final listing = order['marketplace_listings'] as Map<String, dynamic>?;
        return PaymentQuote(
          reference: 'market:${order['id']}',
          title: 'Marketplace delivery',
          lines: [
            PaymentLine(listing?['name'] as String? ?? 'Item price', amount),
            PaymentLine('Delivery fee', fare),
          ],
          details: _routeDetails(request),
          note: 'After payment is confirmed, your delivery becomes available to runners. Opening the bank page does not mark the order as paid.',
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
      if (['food', 'essentials'].contains(request['category']) &&
          (request['item_cost'] == null ||
              request['status'] == 'awaiting_approval')) {
        throw const PaymentException(
          'Wait for the final item cost and approve any extra cost before paying.',
        );
      }
      return PaymentQuote(
        reference: 'delivery:$requestId',
        title: 'Delivery',
        lines: [
          if (request['item_cost'] != null) PaymentLine('Item price', itemCost),
          PaymentLine('Delivery fee', fare),
        ],
        details: _routeDetails(request),
        note: 'Your total includes the item price and delivery fee. The item budget is a spending limit, not an extra charge.',
      );
    } on PostgrestException catch (error) {
      throw PaymentException(error.message);
    }
  }

  Future<PaymentQuote> getTransportQuote(String bookingId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const PaymentException('Please log in again.');
    }
    try {
      final booking = await _client
          .from('transport_bookings')
          .select(
            'id, rider_id, status, payment_status, fare, pickup_name, destination_name, scheduled_at',
          )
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
      return PaymentQuote(
        reference: bookingId,
        title: 'Private ride',
        lines: [PaymentLine('Ride fare', fare)],
        details: _routeDetails(booking),
      );
    } on PostgrestException catch (error) {
      throw PaymentException(error.message);
    }
  }

  Future<PaymentQuote> getCarpoolQuote(String bookingId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const PaymentException('Please log in again.');
    }
    try {
      final booking = await _client
          .from('carpool_bookings')
          .select(
            'id, rider_id, status, payment_status, seats_requested, '
            'carpool_rides(price_per_seat, status, pickup_name, destination_name)',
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
      return PaymentQuote(
        reference: 'carpool:$bookingId',
        title: 'Carpool ride',
        lines: [
          PaymentLine(
            '$seats seat${seats == 1 ? '' : 's'} × RM ${price.toStringAsFixed(2)}',
            total,
          ),
        ],
        details: _routeDetails(ride!),
      );
    } on PostgrestException catch (error) {
      throw PaymentException(error.message);
    }
  }

  Map<String, String> _routeDetails(Map<String, dynamic> row) => {
    if (row['pickup_name'] is String) 'Pickup': row['pickup_name'] as String,
    if (row['destination_name'] is String)
      'Destination': row['destination_name'] as String,
    if (row['instructions'] is String &&
        (row['instructions'] as String).isNotEmpty)
      'Instructions': row['instructions'] as String,
  };

  Future<String> _payQuote(PaymentQuote quote, double? reviewedTotal) async {
    if (!quote.valid || quote.total <= 0) {
      throw const PaymentException('Invalid payment amount.');
    }
    if (reviewedTotal != null &&
        (reviewedTotal * 100).round() != (quote.total * 100).round()) {
      throw const PaymentException(
        'The amount has changed. Go back and review the updated payment before confirming.',
      );
    }
    return createPaymentUrl(bookingId: quote.reference, fare: quote.total);
  }

  Future<String> createDeliveryPaymentUrl(
    String id, {
    double? reviewedTotal,
  }) async => _payQuote(await getDeliveryQuote(id), reviewedTotal);

  Future<PaymentQuote> getMarketplaceQuote(String orderId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const PaymentException('Please log in again.');
    try {
      final row = await _client
          .from('marketplace_orders')
          .select(
            'id,amount,shipping_fee,delivery_address,deal_method,status,payment_status',
          )
          .eq('id', orderId)
          .eq('buyer_id', userId)
          .single();
      final item = (row['amount'] as num?)?.toDouble();
      final shipping = (row['shipping_fee'] as num?)?.toDouble();
      if (row['deal_method'] != 'delivery' ||
          row['status'] != 'pending' ||
          row['payment_status'] != 'unpaid' ||
          item == null ||
          !item.isFinite ||
          item < 0 ||
          shipping == null ||
          !shipping.isFinite ||
          shipping < 0) {
        throw const PaymentException(
          'This order is not awaiting online payment.',
        );
      }
      return PaymentQuote(
        reference: 'market:$orderId',
        title: 'Marketplace purchase',
        lines: [
          PaymentLine('Item price', item),
          PaymentLine('Delivery fee', shipping),
        ],
        details: _routeDetails(
          Map<String, dynamic>.from(row['delivery_address'] as Map? ?? {}),
        ),
        note: 'The seller arranges delivery after payment. Your delivery fee is included; no additional delivery payment is required.',
      );
    } on PostgrestException catch (error) {
      throw PaymentException(error.message);
    }
  }

  Future<String> createMarketplacePaymentUrl(
    String id, {
    double? reviewedTotal,
  }) async => _payQuote(await getMarketplaceQuote(id), reviewedTotal);
  Future<String> createTransportPaymentUrl(
    String id, {
    double? reviewedTotal,
  }) async => _payQuote(await getTransportQuote(id), reviewedTotal);
  Future<String> createCarpoolPaymentUrl(
    String id, {
    double? reviewedTotal,
  }) async => _payQuote(await getCarpoolQuote(id), reviewedTotal);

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
            .select('deal_method,fulfillment_method,shipping_fee')
            .eq('id', bookingId.substring('market:'.length))
            .eq('buyer_id', buyerId)
            .maybeSingle();
        if (order == null ||
            order['deal_method'] == 'meetup' ||
            (order['fulfillment_method'] == 'seller' &&
                order['shipping_fee'] == null)) {
          throw const PaymentException(
            'Arrange payment directly with the seller for this order.',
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
