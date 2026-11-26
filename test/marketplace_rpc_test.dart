import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/marketplace_service.dart';
import 'carpool_service_test.dart' show clientFor;

void main() {
  test('chat order uses server-side listing identity', () async {
    final calls = <http.Request>[];
    final client = await clientFor((r) async {
      calls.add(r);
      return http.Response('"order-id"', 200, request: r,
        headers: {'content-type': 'application/json'});
    });
    addTearDown(client.dispose);
    expect(await MarketplaceService(client: client).getOrCreateOrder(
      listingId: 'listing-id', sellerId: 'seller-id', amount: 25), 'order-id');
    expect(calls, hasLength(1));
    expect(calls.single.url.path, '/rest/v1/rpc/get_or_create_marketplace_order');
    expect(jsonDecode(calls.single.body), {'p_listing_id': 'listing-id'});
  });
  test('COD confirmation sends displayed total to atomic RPC', () async {
    final calls = <http.Request>[];
    final client = await clientFor((r) async {
      calls.add(r);
      return http.Response('"order-id"', 200, request: r,
        headers: {'content-type': 'application/json'});
    });
    addTearDown(client.dispose);
    expect(await MarketplaceService(client: client).confirmPurchase('listing-id', 28), 'order-id');
    expect(calls, hasLength(1));
    expect(calls.single.url.path, '/rest/v1/rpc/confirm_marketplace_purchase');
    expect(jsonDecode(calls.single.body), {'p_listing_id': 'listing-id', 'p_expected_total': 28});
  });
  test('invalid total never reaches backend', () async {
    final client = await clientFor((r) async => throw StateError('Unexpected request'));
    addTearDown(client.dispose);
    await expectLater(MarketplaceService(client: client).confirmPurchase('listing-id', double.nan),
      throwsA(isA<MarketplaceException>()));
  });
  test('checkout rejection is surfaced without fallback writes', () async {
    var calls = 0;
    final client = await clientFor((r) async {
      calls++;
      return http.Response('{"code":"P0001","message":"Price changed"}', 400,
        request: r, headers: {'content-type': 'application/json'});
    });
    addTearDown(client.dispose);
    await expectLater(MarketplaceService(client: client).confirmPurchase('listing-id', 28),
      throwsA(isA<MarketplaceException>().having((e) => e.message, 'message', 'Price changed')));
    expect(calls, 1);
  });
}
