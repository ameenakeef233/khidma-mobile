import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/models/marketplace_listing.dart';

import 'carpool_service_test.dart' show clientFor;

void main() {
  test('chat order uses server-side listing identity', () async {
    final calls = <http.Request>[];
    final client = await clientFor((r) async {
      calls.add(r);
      return http.Response(
        '"order-id"',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    expect(
      await MarketplaceService(client: client).getOrCreateOrder(
        listingId: 'listing-id',
        sellerId: 'seller-id',
        amount: 25,
      ),
      'order-id',
    );
    expect(calls, hasLength(1));
    expect(
      calls.single.url.path,
      '/rest/v1/rpc/get_or_create_marketplace_order',
    );
    expect(jsonDecode(calls.single.body), {'p_listing_id': 'listing-id'});
  });
  test('COD confirmation sends displayed total to atomic RPC', () async {
    final calls = <http.Request>[];
    final client = await clientFor((r) async {
      calls.add(r);
      return http.Response(
        '"order-id"',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    expect(
      await MarketplaceService(client: client)
          .confirmPurchase('listing-id', 28),
      'order-id',
    );
    expect(calls, hasLength(1));
    expect(calls.single.url.path, '/rest/v1/rpc/confirm_marketplace_purchase');
    expect(jsonDecode(calls.single.body), {
      'p_listing_id': 'listing-id',
      'p_expected_total': 28,
    });
  });
  test('invalid total never reaches backend', () async {
    final client = await clientFor(
      (r) async => throw StateError('Unexpected request'),
    );
    addTearDown(client.dispose);
    await expectLater(
      MarketplaceService(client: client)
          .confirmPurchase('listing-id', double.nan),
      throwsA(isA<MarketplaceException>()),
    );
  });

  test('seller payment confirmation excludes runner orders', () async {
    late http.Request sent;
    final client = await clientFor((r) async {
      sent = r;
      return http.Response(
        '[{"id":"order-id"}]',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await MarketplaceService(client: client).markOrderAsPaid('order-id');
    expect(sent.url.queryParameters['seller_id'], 'eq.qa-rider');
    expect(sent.url.queryParameters['status'], 'eq.pending');
    expect(sent.url.queryParameters['payment_status'], 'eq.unpaid');
    expect(sent.url.queryParameters['delivery_request_id'], 'is.null');
    expect(
      sent.url.queryParameters['or'],
      '(deal_method.in.(cod,meetup),fulfillment_method.eq.seller)',
    );
  });

  test('delivery orders cannot be marked paid by the seller', () async {
    final client = await clientFor(
      (r) async => http.Response(
        '[]',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.dispose);
    await expectLater(
      MarketplaceService(client: client).markOrderAsPaid('delivery-order'),
      throwsA(isA<MarketplaceException>()),
    );
  });
  test('checkout rejection is surfaced without fallback writes', () async {
    var calls = 0;
    final client = await clientFor((r) async {
      calls++;
      return http.Response(
        '{"code":"P0001","message":"Price changed"}',
        400,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await expectLater(
      MarketplaceService(client: client).confirmPurchase('listing-id', 28),
      throwsA(
        isA<MarketplaceException>().having(
          (e) => e.message,
          'message',
          'Price changed',
        ),
      ),
    );
    expect(calls, 1);
  });
  MarketplaceListing deliveryListing() => MarketplaceListing(
    id: 'listing-id',
    sellerId: 'seller-id',
    name: 'QA parcel',
    price: 25,
    status: 'available',
    dealMethod: 'delivery',
    pickupLat: 2,
    pickupLng: 102,
    createdAt: DateTime.utc(2026),
  );

  test(
    'delivery checkout sends displayed item price with the route quote',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((r) async {
        calls.add(r);
        return http.Response(
          '{"orderId":"order-id","deliveryRequestId":"delivery-id"}',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final result = await MarketplaceService(client: client)
          .createDeliveryOrder(
            listing: deliveryListing(),
            destinationName: 'QA destination',
            destinationLat: 2,
            destinationLng: 103,
            distanceKm: 5,
            deliveryFare: 4.5,
          );
      expect(result['orderId'], 'order-id');
      expect(calls, hasLength(1));
      expect(jsonDecode(calls.single.body), {
        'p_listing_id': 'listing-id',
        'p_destination_name': 'QA destination',
        'p_destination_lat': 2,
        'p_destination_lng': 103,
        'p_distance_km': 5,
        'p_fare': 4.5,
        'p_expected_price': 25,
      });
    },
  );

  test(
    'incorrect delivery fee and blank destination never reach backend',
    () async {
      final client = await clientFor(
        (r) async => throw StateError('Unexpected request'),
      );
      addTearDown(client.dispose);
      final service = MarketplaceService(client: client);
      for (final quote in [(4.0, 'QA destination'), (4.5, '   ')]) {
        await expectLater(
          service.createDeliveryOrder(
            listing: deliveryListing(),
            destinationName: quote.$2,
            destinationLat: 2,
            destinationLng: 103,
            distanceKm: 5,
            deliveryFare: quote.$1,
          ),
          throwsA(isA<MarketplaceException>()),
        );
      }
    },
  );
  test(
    'interrupted checkout recovers persisted amount and delivery reference',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((r) async {
        calls.add(r);
        return http.Response(
          jsonEncode({
            'id': 'order-id',
            'amount': 25,
            'status': 'pending',
            'payment_status': 'unpaid',
            'delivery_request_id': 'delivery-id',
            'delivery_requests': {
              'id': 'delivery-id',
              'rider_id': 'qa-rider',
              'status': 'pending_payment',
              'fare': 4.5,
            },
          }),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final checkout = await MarketplaceService(client: client)
          .getDeliveryCheckout('listing-id');
      expect(checkout?.orderId, 'order-id');
      expect(checkout?.deliveryRequestId, 'delivery-id');
      expect(checkout?.total, 29.5);
      expect(checkout?.awaitingPayment, isTrue);
      expect(calls.single.method, 'GET');
      expect(calls.single.url.queryParameters['buyer_id'], 'eq.qa-rider');
    },
  );

  test('checkout lookup failure does not become an absent order', () async {
    final client = await clientFor(
      (r) async => http.Response(
        '{"code":"42501","message":"Permission denied"}',
        403,
        request: r,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.dispose);
    await expectLater(
      MarketplaceService(client: client).getDeliveryCheckout('listing-id'),
      throwsA(isA<MarketplaceException>()),
    );
  });

  test('completed delivery checkout never offers payment again', () async {
    final client = await clientFor(
      (r) async => http.Response(
        jsonEncode({
          'id': 'order-id',
          'amount': 25,
          'status': 'pending',
          'payment_status': 'paid',
          'delivery_request_id': 'delivery-id',
          'delivery_requests': {
            'id': 'delivery-id',
            'rider_id': 'qa-rider',
            'status': 'completed',
            'fare': 4.5,
          },
        }),
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.dispose);
    final checkout = await MarketplaceService(client: client)
        .getDeliveryCheckout('listing-id');
    expect(checkout?.awaitingPayment, isFalse);
  });
}
