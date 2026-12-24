import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/models/transport_booking.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/models/marketplace_order.dart';
import 'package:fyptest/models/service_chat_context.dart';
import 'package:fyptest/models/selected_location.dart';
import 'package:fyptest/services/booking_service.dart';
import 'package:fyptest/services/delivery_service.dart';
import 'package:fyptest/services/delivery_fare_service.dart';
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/widgets/solo_ride_review.dart';
import 'package:fyptest/widgets/destination_remark.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/pages/marketplace_chat_page.dart';

import 'carpool_service_test.dart' show clientFor;

void main() {
  test(
    'marketplace chat context describes an item without claiming a purchase',
    () {
      const context = ServiceChatContext(
        kind: 'marketplace',
        id: 'chat-123456',
        title: 'Book',
        targetId: 'item',
      );
      expect(context.label, 'Marketplace · Item');
    },
  );
  test('ride and delivery remarks are trimmed and stored independently of address/instructions', () async {
    final writes = <Map<String, dynamic>>[];
    final client = await clientFor((r) async {
      writes.add(jsonDecode(r.body) as Map<String, dynamic>);
      return http.Response(
        '{"id":"request"}',
        201,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await BookingService(client: client).createBooking(
      pickupName: 'Campus',
      pickupLat: 2.22,
      pickupLng: 102.45,
      destinationName: 'Library',
      destinationLat: 2.23,
      destinationLng: 102.46,
      distanceKm: 1,
      fare: 4,
      scheduledAt: DateTime(2026, 12, 25),
      destinationRemark: '  Level 2, near the lift  ',
    );
    await DeliveryService(client: client).createRequest(
      pickupName: 'Campus',
      pickupLat: 2.22,
      pickupLng: 102.45,
      destinationName: 'Library',
      destinationLat: 2.23,
      destinationLng: 102.46,
      distanceKm: 1,
      fare: 4,
      category: 'parcel',
      instructions: 'Collect a parcel',
      destinationRemark: '  Room B-12  ',
    );
    expect(writes[0]['destination_remark'], 'Level 2, near the lift');
    expect(writes[0]['destination_name'], 'Library');
    expect(writes[1]['destination_remark'], 'Room B-12');
    expect(writes[1]['instructions'], 'Collect a parcel');
  });

  test('optional legacy remarks parse safely and new remarks survive model parsing', () {
    final row = {
      'id': 'request',
      'rider_id': 'rider',
      'created_at': '2026-12-25T00:00:00Z',
      'scheduled_at': '2026-12-25T00:00:00Z',
    };
    expect(TransportBooking.fromMap(row).destinationRemark, isNull);
    expect(DeliveryRequest.fromMap(row).destinationRemark, isNull);
    row['destination_remark'] = 'Room B-12';
    expect(TransportBooking.fromMap(row).destinationRemark, 'Room B-12');
    expect(DeliveryRequest.fromMap(row).destinationRemark, 'Room B-12');
  });

  test(
    'marketplace delivery uses atomic checkout with the destination remark',
    () async {
      late http.Request sent;
      final client = await clientFor((r) async {
        sent = r;
        return http.Response(
          '{"orderId":"order","deliveryRequestId":"delivery"}',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      await MarketplaceService(client: client).createDeliveryOrder(
        listing: MarketplaceListing.fromMap({
          'id': 'item',
          'seller_id': 'seller',
          'name': 'Book',
          'price': 20,
          'status': 'available',
          'pickup_lat': 2.22,
          'pickup_lng': 102.45,
          'deal_method': 'delivery',
          'fulfillment_method': 'khidma',
          'created_at': '2026-12-25T00:00:00Z',
        }),
        destinationName: 'Library',
        destinationLat: 2.23,
        destinationLng: 102.46,
        distanceKm: 1,
        deliveryFare: DeliveryFareService.deliveryFee(1),
        destinationRemark: '  Level 2  ',
      );
      expect(
        sent.url.path,
        '/rest/v1/rpc/create_marketplace_delivery_order_with_remark',
      );
      expect(jsonDecode(sent.body)['p_destination_remark'], 'Level 2');
    },
  );

  test(
    'unpaid chat records stay out of both purchase and sales histories',
    () async {
      final client = await clientFor(
        (r) async => http.Response(
          jsonEncode([
            {'id': 'chat', 'payment_status': 'unpaid', 'deal_method': null},
            {
              'id': 'checkout',
              'payment_status': 'unpaid',
              'deal_method': 'delivery',
            },
            {
              'id': 'purchase',
              'payment_status': 'paid',
              'deal_method': 'delivery',
            },
            {
              'id': 'refunded',
              'payment_status': 'refunded',
              'deal_method': 'delivery',
            },
          ]),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        ),
      );
      addTearDown(client.dispose);
      final service = MarketplaceService(client: client);
      expect((await service.watchMyPurchasesRaw().first).map((r) => r['id']), [
        'purchase',
        'refunded',
      ]);
      expect((await service.watchMySalesRaw().first).map((r) => r['id']), [
        'purchase',
        'refunded',
      ]);
    },
  );

  testWidgets(
    'an unpaid item chat exposes no order, payment or ongoing status',
    (tester) async {
      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: Scaffold(
            body: MarketplaceOrderPanel(
              order: MarketplaceOrder(
                id: 'chat',
                listingId: 'item',
                buyerId: 'buyer',
                sellerId: 'seller',
                amount: 20,
                status: 'pending',
                paymentStatus: 'unpaid',
                createdAt: DateTime(2026, 12, 25),
              ),
              onViewItem: () => opened++,
            ),
          ),
        ),
      );
      expect(find.text('About this item'), findsOneWidget);
      for (final label in ['Order details', 'Unpaid', 'Pending', 'Ongoing']) {
        expect(find.textContaining(label), findsNothing);
      }
      await tester.tap(find.text('About this item'));
      expect(opened, 1);
    },
  );

  testWidgets(
    'quick ride review allows remarks and requires explicit confirmation',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      var confirmations = 0;
      const place = SelectedLocation(
        placeId: 'place',
        name: 'Library',
        address: 'Campus',
        latitude: 2.22,
        longitude: 102.45,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  final result = await showModalBottomSheet<bool>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => SoloRideReview(
                      pickup: place,
                      destination: place,
                      distanceKm: 1,
                      fare: 4,
                      pickupTime: 'ASAP',
                      remarkController: controller,
                    ),
                  );
                  if (result == true) confirmations++;
                },
                child: const Text('Review'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(confirmations, 0);
      await tester.enterText(
        find.descendant(
          of: find.byType(DestinationRemarkField),
          matching: find.byType(TextField),
        ),
        'Level 2',
      );
      await tester.ensureVisible(find.text('Confirm & find driver'));
      await tester.tap(find.text('Confirm & find driver'));
      await tester.pumpAndSettle();
      expect(confirmations, 1);
      expect(controller.text, 'Level 2');
    },
  );
  testWidgets('quick review cannot confirm while no drivers are online', (
    tester,
  ) async {
    const place = SelectedLocation(
      placeId: 'place',
      name: 'Library',
      address: 'Campus',
      latitude: 2.22,
      longitude: 102.45,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        home: Scaffold(
          body: SoloRideReview(
            pickup: place,
            destination: place,
            distanceKm: 1,
            fare: 4,
            pickupTime: 'ASAP',
            canConfirm: false,
          ),
        ),
      ),
    );
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'No drivers online'),
    );
    expect(button.onPressed, isNull);
    expect(find.text('Edit trip'), findsOneWidget);
  });
}
