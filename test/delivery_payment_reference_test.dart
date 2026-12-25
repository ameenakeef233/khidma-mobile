import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/payment_service.dart';

import 'carpool_service_test.dart' show clientFor;

void main() {
  test(
    'normal delivery payment combines actual item cost and agreed fee once',
    () async {
      Map<String, dynamic>? bill;
      final client = await clientFor((request) async {
        if (request.url.path.endsWith('/delivery_requests'))
          return _json(request, {
            'id': 'delivery-id',
            'rider_id': 'qa-rider',
            'status': 'purchased',
            'payment_status': 'unpaid',
            'category': 'food',
            'fare': 3,
            'item_cost': 8.5,
          });
        if (request.url.path.endsWith('/marketplace_orders'))
          return _json(request, []);
        bill = jsonDecode(request.body);
        return _json(request, {'paymentUrl': 'https://qa.invalid/bill'});
      });
      addTearDown(client.dispose);
      final payment = PaymentService(client: client);
      final quote = await payment.getDeliveryQuote('delivery-id');
      expect(quote.lines.map((line) => line.label), [
        'Item price',
        'Delivery fee',
      ]);
      expect(quote.total, 11.5);
      await payment.createDeliveryPaymentUrl(
        'delivery-id',
        reviewedTotal: 11.5,
      );
      expect(bill, {'bookingId': 'delivery:delivery-id', 'fare': 11.5});
    },
  );
  for (final linked in [true, false]) {
    test(
      'delivery payment uses ${linked ? 'market order and combined quote' : 'delivery and purchase cost'}',
      () async {
        Map<String, dynamic>? payment;
        final client = await clientFor((r) async {
          Object body;
          if (r.url.path.endsWith('/delivery_requests')) {
            body = {
              'id': 'delivery-id',
              'rider_id': 'qa-rider',
              'status': linked ? 'pending_payment' : 'completed',
              'payment_status': 'unpaid',
              'fare': 4.5,
              'item_cost': 8,
            };
          } else if (r.url.path.endsWith('/marketplace_orders')) {
            body = linked
                ? {
                    'id': 'order-id',
                    'buyer_id': 'qa-rider',
                    'amount': 25,
                    'status': 'pending',
                    'payment_status': 'unpaid',
                    'deal_method': 'delivery',
                  }
                : [];
          } else {
            payment = jsonDecode(r.body) as Map<String, dynamic>;
            body = {'paymentUrl': 'https://qa.invalid/bill'};
          }
          return http.Response(
            jsonEncode(body),
            200,
            request: r,
            headers: {'content-type': 'application/json'},
          );
        });
        addTearDown(client.dispose);
        await PaymentService(client: client)
            .createDeliveryPaymentUrl('delivery-id');
        expect(payment, {
          'bookingId': linked ? 'market:order-id' : 'delivery:delivery-id',
          'fare': linked ? 29.5 : 12.5,
        });
      },
    );
  }
  test('review quote includes stored item price and delivery without creating a bill', () async {
    var bills = 0;
    final client = await clientFor((request) async {
      if (request.url.path.contains('/functions/')) bills++;
      return _json(
        request,
        request.url.path.endsWith('/delivery_requests')
            ? {
                'id': 'delivery-id',
                'rider_id': 'qa-rider',
                'status': 'pending_payment',
                'payment_status': 'unpaid',
                'fare': 4.5,
                'pickup_name': 'Seller',
                'destination_name': 'Campus',
              }
            : {
                'id': 'order-id',
                'buyer_id': 'qa-rider',
                'amount': 25,
                'status': 'pending',
                'payment_status': 'unpaid',
                'marketplace_listings': {'name': 'Textbook'},
              },
      );
    });
    addTearDown(client.dispose);
    final quote = await PaymentService(client: client)
        .getDeliveryQuote('delivery-id');
    expect(quote.lines.map((line) => line.label), ['Textbook', 'Delivery fee']);
    expect(quote.lines.map((line) => line.amount), [25, 4.5]);
    expect(quote.total, 29.5);
    expect(quote.details, {'Pickup': 'Seller', 'Destination': 'Campus'});
    expect(bills, 0);
  });

  test('changed price cannot create a bill for an unreviewed amount', () async {
    var bills = 0;
    final client = await clientFor((request) async {
      if (request.url.path.contains('/functions/')) bills++;
      return _json(request, {
        'id': 'booking-id',
        'rider_id': 'qa-rider',
        'status': 'accepted',
        'payment_status': 'unpaid',
        'fare': 13,
      });
    });
    addTearDown(client.dispose);
    await expectLater(
      PaymentService(client: client)
          .createTransportPaymentUrl('booking-id', reviewedTotal: 12.5),
      throwsA(isA<PaymentException>()),
    );
    expect(bills, 0);
  });

  for (final status in ['accepted', 'awaiting_approval']) {
    test(
      'food delivery $status cannot pay before final item costs are approved',
      () async {
        var bills = 0;
        final client = await clientFor((request) async {
          if (request.url.path.contains('/functions/')) bills++;
          return _json(
            request,
            request.url.path.endsWith('/delivery_requests')
                ? {
                    'id': 'delivery-id',
                    'rider_id': 'qa-rider',
                    'status': status,
                    'payment_status': 'unpaid',
                    'fare': 4.5,
                    'category': 'food',
                    'item_cost': status == 'accepted' ? null : 20,
                  }
                : [],
          );
        });
        addTearDown(client.dispose);
        await expectLater(
          PaymentService(client: client)
              .createDeliveryPaymentUrl('delivery-id'),
          throwsA(isA<PaymentException>()),
        );
        expect(bills, 0);
      },
    );
  }

  test('missing linked order fails closed before payment initiation', () async {
    var billCalls = 0;
    final client = await clientFor((r) async {
      if (r.url.path.contains('/functions/')) billCalls++;
      final body = r.url.path.endsWith('/delivery_requests')
          ? {
              'id': 'delivery-id',
              'rider_id': 'qa-rider',
              'status': 'pending_payment',
              'payment_status': 'unpaid',
              'fare': 4.5,
            }
          : [];
      return http.Response(
        jsonEncode(body),
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await expectLater(
      PaymentService(client: client).createDeliveryPaymentUrl('delivery-id'),
      throwsA(isA<PaymentException>()),
    );
    expect(billCalls, 0);
  });

  for (final method in ['meetup', 'seller']) {
    test('$method order cannot create an online payment bill', () async {
      var billCalls = 0;
      final client = await clientFor((request) async {
        if (request.url.path.contains('/functions/')) billCalls++;
        return _json(request, {
          'deal_method': method == 'meetup' ? 'meetup' : 'delivery',
          'fulfillment_method': method == 'seller' ? 'seller' : null,
        });
      });
      addTearDown(client.dispose);
      await expectLater(
        PaymentService(client: client)
            .createPaymentUrl(bookingId: 'market:qa-order', fare: 10),
        throwsA(isA<PaymentException>()),
      );
      expect(billCalls, 0);
    });
  }
  test('transport payment reloads the authenticated booking fare', () async {
    final calls = <http.Request>[];
    final client = await clientFor((request) async {
      calls.add(request);
      if (request.url.path.endsWith('/transport_bookings')) {
        return _json(request, {
          'id': 'booking-id',
          'rider_id': 'qa-rider',
          'status': 'completed',
          'payment_status': 'unpaid',
          'fare': 12.5,
        });
      }
      return _json(request, {'paymentUrl': 'https://qa.invalid/transport'});
    });
    addTearDown(client.dispose);
    await PaymentService(client: client)
        .createTransportPaymentUrl('booking-id');
    expect(calls.first.url.queryParameters['rider_id'], 'eq.qa-rider');
    expect(jsonDecode(calls.last.body), {
      'bookingId': 'booking-id',
      'fare': 12.5,
    });
  });

  test(
    'carpool payment reloads seats and price and rejects cancelled rides',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((request) async {
        calls.add(request);
        if (request.url.path.endsWith('/carpool_bookings')) {
          return _json(request, {
            'id': 'booking-id',
            'rider_id': 'qa-rider',
            'status': 'accepted',
            'payment_status': 'unpaid',
            'seats_requested': 2,
            'carpool_rides': {'price_per_seat': 6.25, 'status': 'open'},
          });
        }
        return _json(request, {'paymentUrl': 'https://qa.invalid/carpool'});
      });
      addTearDown(client.dispose);
      await PaymentService(client: client)
          .createCarpoolPaymentUrl('booking-id');
      expect(calls.first.url.queryParameters['rider_id'], 'eq.qa-rider');
      expect(jsonDecode(calls.last.body), {
        'bookingId': 'carpool:booking-id',
        'fare': 12.5,
      });
    },
  );
}

http.Response _json(http.Request request, Object body) => http.Response(
  jsonEncode(body),
  200,
  request: request,
  headers: {'content-type': 'application/json'},
);
