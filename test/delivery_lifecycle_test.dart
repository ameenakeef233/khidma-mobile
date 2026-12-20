import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/delivery_service.dart';
import 'package:fyptest/models/delivery_request.dart';

import 'carpool_service_test.dart' show clientFor, driverClientFor;

http.Response response(http.Request r, String body) => http.Response(
  body,
  200,
  request: r,
  headers: {'content-type': 'application/json'},
);

void main() {
  test('delivery model preserves destination coordinates', () {
    final request = DeliveryRequest.fromMap({
      'id': 'qa',
      'rider_id': 'rider',
      'destination_lat': 2.5,
      'destination_lng': 102.8,
      'created_at': '2026-11-26T00:00:00Z',
    });
    expect(request.destinationLat, 2.5);
    expect(request.destinationLng, 102.8);
  });

  test('accept excludes own request and requires finding status', () async {
    final client = await driverClientFor((r) async {
      expect(r.method, 'PATCH');
      expect(r.url.queryParameters['rider_id'], 'neq.qa-rider');
      expect(r.url.queryParameters['status'], 'eq.finding_driver');
      expect(jsonDecode(r.body), {
        'driver_id': 'qa-rider',
        'status': 'accepted',
      });
      return response(r, '[{"id":"qa"}]');
    });
    addTearDown(client.dispose);
    await DeliveryService(client: client).acceptRequest('qa');
  });

  test('stale cancellation fails instead of reporting success', () async {
    final client = await clientFor((r) async {
      expect(
        r.url.queryParameters['or'],
        '(rider_id.eq.qa-rider,driver_id.eq.qa-rider)',
      );
      return response(r, '[]');
    });
    addTearDown(client.dispose);
    await expectLater(
      DeliveryService(client: client).cancelRequest('qa'),
      throwsA(isA<DeliveryException>()),
    );
  });

  for (final category in ['food', 'parcel']) {
    test('start delivery enforces prior status for $category', () async {
      final client = await driverClientFor((r) async {
        expect(r.url.queryParameters['driver_id'], 'eq.qa-rider');
        expect(
          r.url.queryParameters['status'],
          category == 'food' ? 'in.("purchased")' : 'in.("accepted")',
        );
        expect(jsonDecode(r.body), {'status': 'in_progress'});
        return response(r, '[{"id":"qa"}]');
      });
      addTearDown(client.dispose);
      await DeliveryService(client: client).startDelivery('qa', category);
    });
  }

  for (final cost in [8.0, 12.0]) {
    test('purchase cost $cost selects correct approval status', () async {
      final client = await driverClientFor((r) async {
        if (r.method == 'GET') {
          expect(r.url.queryParameters['driver_id'], 'eq.qa-rider');
          return response(r, '{"item_budget":10}');
        }
        expect(jsonDecode(r.body), {
          'status': cost > 10 ? 'awaiting_approval' : 'purchased',
          'item_cost': cost,
          'receipt_url': 'https://qa.invalid/receipt',
        });
        return response(r, '[{"id":"qa"}]');
      });
      addTearDown(client.dispose);
      await DeliveryService(client: client).submitPurchase(
        'qa',
        itemCost: cost,
        receiptUrl: 'https://qa.invalid/receipt',
      );
    });
  }

  test('invalid purchase cost is rejected before network request', () async {
    final client = await driverClientFor(
      (r) async => throw StateError('Unexpected request'),
    );
    addTearDown(client.dispose);
    await expectLater(
      DeliveryService(client: client).submitPurchase(
        'qa',
        itemCost: double.nan,
        receiptUrl: 'https://qa.invalid/receipt',
      ),
      throwsA(isA<DeliveryException>()),
    );
  });

  test(
    'cash payment is scoped to the driver and an unpaid active delivery',
    () async {
      final client = await clientFor((r) async {
        expect(r.method, 'PATCH');
        expect(r.url.queryParameters['driver_id'], 'eq.qa-rider');
        expect(r.url.queryParameters['payment_status'], 'eq.unpaid');
        expect(
          r.url.queryParameters['status'],
          'in.("accepted","purchased","in_progress","completed")',
        );
        expect(jsonDecode(r.body), {
          'payment_status': 'paid',
          'payment_method': 'cash',
        });
        return response(r, '[{"id":"qa"}]');
      });
      addTearDown(client.dispose);
      await DeliveryService(client: client).markAsPaid('qa');
    },
  );

  test(
    'stale or unauthorized cash payment fails without claiming success',
    () async {
      final client = await clientFor((r) async => response(r, '[]'));
      addTearDown(client.dispose);
      await expectLater(
        DeliveryService(client: client).markAsPaid('qa'),
        throwsA(isA<DeliveryException>()),
      );
    },
  );
}
