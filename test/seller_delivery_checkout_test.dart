import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/models/marketplace_order.dart';
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/services/payment_service.dart';
import 'package:fyptest/widgets/seller_delivery_choice.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'carpool_service_test.dart' show clientFor;
import 'radar_publication_flow_test.dart' show reply;

Map<String, dynamic> orderRow({String payment = 'unpaid', String? method}) => {
  'id': 'order',
  'listing_id': 'listing',
  'buyer_id': 'qa-rider',
  'seller_id': 'seller',
  'amount': 20,
  'shipping_fee': 5,
  'deal_method': 'delivery',
  'fulfillment_method': method,
  'status': 'pending',
  'payment_status': payment,
  'delivery_address': {'pickup_name': 'Shop', 'destination_name': 'Room'},
  'created_at': '2027-01-02T00:00:00Z',
};

class _Shipping extends MarketplaceService {
  _Shipping(SupabaseClient client) : super(client: client);
  final choices = <String>[];
  @override
  Future<void> chooseShipping(String orderId, String method) async {
    choices.add('$orderId:$method');
  }
}

void main() {
  late SupabaseClient widgetClient;
  setUpAll(() {
    widgetClient = SupabaseClient(
      'https://qa.invalid',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  });
  tearDownAll(() => widgetClient.dispose());
  test(
    'checkout stores price and shipping quote without creating a runner job',
    () async {
      final requests = <Map<String, dynamic>>[];
      final client = await clientFor((request) async {
        expect(request.url.path, endsWith('/rpc/create_marketplace_checkout'));
        requests.add(jsonDecode(request.body));
        return reply(request, 'order');
      });
      addTearDown(client.dispose);
      final listing = MarketplaceListing.fromMap({
        'id': 'listing',
        'seller_id': 'seller',
        'name': 'Book',
        'price': 20,
        'deal_method': 'delivery',
        'created_at': '2027-01-02T00:00:00Z',
      });
      final id = await MarketplaceService(client: client).createCheckout(
        listing: listing,
        destinationName: 'Room',
        destinationLat: 2.2,
        destinationLng: 102.4,
        destinationRemark: ' Level 2 ',
        distanceKm: 1,
        shippingFee: 5,
      );
      expect(id, 'order');
      expect(requests.single['p_expected_price'], 20);
      expect(requests.single['p_expected_shipping_fee'], 5);
      expect(requests.single['p_destination_remark'], 'Level 2');
      expect(requests.single.containsKey('p_fulfillment_method'), false);
    },
  );

  test('buyer pays the stored item price and delivery fee together', () async {
    Map<String, dynamic>? bill;
    final client = await clientFor((request) async {
      if (request.url.path.endsWith('/marketplace_orders')) {
        expect(request.url.queryParameters['buyer_id'], 'eq.qa-rider');
        return reply(request, orderRow());
      }
      bill = jsonDecode(request.body);
      return reply(request, {'paymentUrl': 'https://qa.invalid/bill'});
    });
    addTearDown(client.dispose);
    final payment = PaymentService(client: client);
    final quote = await payment.getMarketplaceQuote('order');
    expect(quote.lines.map((line) => line.label), [
      'Item price',
      'Delivery fee',
    ]);
    expect(quote.lines.map((line) => line.amount), [20, 5]);
    expect(quote.total, 25);
    await payment.createMarketplacePaymentUrl('order', reviewedTotal: 25);
    expect(bill, {'bookingId': 'market:order', 'fare': 25});
  });

  test(
    'stale reviewed total and already paid checkout cannot create a bill',
    () async {
      for (final paid in [false, true]) {
        var bills = 0;
        final client = await clientFor((request) async {
          if (request.url.path.contains('/functions/')) bills++;
          return reply(request, orderRow(payment: paid ? 'paid' : 'unpaid'));
        });
        addTearDown(client.dispose);
        await expectLater(
          PaymentService(client: client)
              .createMarketplacePaymentUrl('order', reviewedTotal: 20),
          throwsA(isA<PaymentException>()),
        );
        expect(bills, 0);
      }
    },
  );

  test('only paid undecided purchases ask seller to arrange delivery', () {
    expect(MarketplaceOrder.fromMap(orderRow()).needsShippingChoice, false);
    final paid = MarketplaceOrder.fromMap(orderRow(payment: 'paid'));
    expect(paid.needsShippingChoice, true);
    expect(paid.total, 25);
    expect(
      MarketplaceOrder.fromMap(orderRow(payment: 'paid', method: 'seller'))
          .needsShippingChoice,
      false,
    );
  });

  for (final method in ['khidma', 'seller']) {
    testWidgets(
      'seller can choose $method with clear fee explanation at large text',
      (tester) async {
        final service = _Shipping(widgetClient);
        var changes = 0;
        await tester.binding.setSurfaceSize(const Size(320, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 1000),
                textScaler: TextScaler.linear(1.7),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: SellerDeliveryChoice(
                      order: MarketplaceOrder.fromMap(
                        orderRow(payment: 'paid'),
                      ),
                      service: service,
                      onChanged: () => changes++,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final button = find.text(
          method == 'khidma' ? 'Use KHIDMA delivery' : 'I’ll send it myself',
        );
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.textContaining('RM 5.00'), findsWidgets);
        if (method == 'seller')
          expect(
            find.textContaining('cover any extra courier cost'),
            findsOneWidget,
          );
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();
        expect(service.choices, ['order:$method']);
        expect(changes, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
