import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/booking_service.dart';

import 'carpool_service_test.dart' show driverClientFor;

void main() {
  for (final action in [
    'accept',
    'head',
    'pickup',
    'start',
    'complete',
    'cancel',
  ]) {
    for (final stale in [false, true]) {
      test(
        '$action ${stale ? "rejects stale state" : "uses guarded update"}',
        () async {
          final calls = <http.Request>[];
          final client = await driverClientFor((r) async {
            calls.add(r);
            return http.Response(
              stale ? '[]' : '[{"id":"qa-booking"}]',
              200,
              request: r,
              headers: {'content-type': 'application/json'},
            );
          });
          addTearDown(client.dispose);
          final service = BookingService(client: client);
          final operation = switch (action) {
            'accept' => service.acceptBooking,
            'head' => service.headToPickup,
            'pickup' => service.confirmPickup,
            'start' => service.startTrip,
            'complete' => service.completeTrip,
            _ => service.cancelBooking,
          };
          if (stale) {
            await expectLater(
              operation('qa-booking'),
              throwsA(isA<BookingException>()),
            );
          } else {
            await operation('qa-booking');
          }
          expect(calls, hasLength(1));
          final request = calls.single;
          expect(request.method, 'PATCH');
          expect(request.url.path, '/rest/v1/transport_bookings');
          final params = request.url.queryParameters;
          expect(params['id'], 'eq.qa-booking');
          final body = jsonDecode(request.body);
          switch (action) {
            case 'accept':
              expect(params['status'], 'eq.finding_driver');
              expect(params['rider_id'], 'neq.qa-rider');
              expect(body, {'driver_id': 'qa-rider', 'status': 'accepted'});
              break;
            case 'head':
            case 'pickup':
              expect(params['driver_id'], 'eq.qa-rider');
              expect(params['status'], 'eq.accepted');
              expect(
                params['pickup_phase'],
                action == 'head' ? 'eq.assigned' : 'eq.heading_to_pickup',
              );
              expect(body, {
                'pickup_phase': action == 'head'
                    ? 'heading_to_pickup'
                    : 'picked_up',
              });
              break;
            case 'start':
              expect(params['status'], 'eq.accepted');
              expect(params['driver_id'], 'eq.qa-rider');
              expect(params['pickup_phase'], 'eq.picked_up');
              expect(body, {'status': 'in_progress'});
              break;
            case 'complete':
              expect(params['status'], 'eq.in_progress');
              expect(params['driver_id'], 'eq.qa-rider');
              expect(body, {'status': 'completed'});
              break;
            case 'cancel':
              expect(params['status'], 'in.("finding_driver","accepted")');
              expect(
                params['or'],
                '(rider_id.eq.qa-rider,driver_id.eq.qa-rider)',
              );
              expect(params['pickup_phase'], 'neq.picked_up');
              expect(body, {'status': 'cancelled'});
              break;
          }
        },
      );
    }
  }
}
