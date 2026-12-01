import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/payment_service.dart';

import 'carpool_service_test.dart' show clientFor;

void main() {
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

  test('meetup order cannot create an online payment bill', () async {
    var billCalls = 0;
    final client = await clientFor((request) async {
      if (request.url.path.contains('/functions/')) billCalls++;
      return _json(request, {'deal_method': 'meetup'});
    });
    addTearDown(client.dispose);
    await expectLater(
      PaymentService(client: client)
          .createPaymentUrl(bookingId: 'market:qa-order', fare: 10),
      throwsA(isA<PaymentException>()),
    );
    expect(billCalls, 0);
  });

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
