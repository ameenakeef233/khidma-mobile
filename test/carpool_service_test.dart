import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/services/carpool_service.dart';
import 'package:fyptest/services/booking_service.dart';

Future<SupabaseClient> clientFor(
  Future<http.Response> Function(http.Request) handler, {
  bool driverMode = false,
}) async {
  final client = SupabaseClient(
    'https://qa.invalid',
    'test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient(handler),
  );
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'exp': 4102444800, 'sub': 'qa-rider'})))
      .replaceAll('=', '');
  await client.auth.recoverSession(
    jsonEncode({
      'access_token': 'e30.$payload.synthetic',
      'refresh_token': 'synthetic',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': 'qa-rider',
        'app_metadata': {},
        'user_metadata': {'khidma_mode': driverMode ? 'driver' : 'normal'},
        'aud': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
      },
    }),
  );
  return client;
}

Future<SupabaseClient> driverClientFor(
  Future<http.Response> Function(http.Request) handler,
) => clientFor(handler, driverMode: true);

void main() {
  test(
    'instant join delegates one seat to atomic RPC, not direct table writes',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((r) async {
        calls.add(r);
        return http.Response(
          '"booking-id"',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      await CarpoolService(client: client)
          .requestBooking(rideId: 'qa-ride', seats: 1);
      expect(calls, hasLength(1));
      expect(calls.single.url.path, '/rest/v1/rpc/join_carpool_ride');
      expect(jsonDecode(calls.single.body), {
        'p_ride_id': 'qa-ride',
        'p_seats': 1,
      });
    },
  );
  test('last-seat rejection and duplicate join are surfaced without fallback writes', () async {
    var calls = 0;
    final client = await clientFor((r) async {
      calls++;
      return http.Response(
        jsonEncode({'code': 'P0001', 'message': 'No seats available'}),
        400,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await expectLater(
      CarpoolService(client: client)
          .requestBooking(rideId: 'qa-ride', seats: 1),
      throwsA(
        isA<CarpoolException>().having(
          (e) => e.message,
          'message',
          'No seats available',
        ),
      ),
    );
    expect(calls, 1);
  });
  test('leaving delegates to existing RPC without changing its cancellation policy', () async {
    late http.Request sent;
    final client = await clientFor((r) async {
      sent = r;
      return http.Response('', 204, request: r);
    });
    addTearDown(client.dispose);
    await CarpoolService(client: client).cancelBooking('qa-booking');
    expect(sent.url.path, '/rest/v1/rpc/leave_carpool_ride');
    expect(jsonDecode(sent.body), {'p_booking_id': 'qa-booking'});
  });
  test('posting stores UTC departure and preserves per-seat price', () async {
    late http.Request sent;
    final client = await driverClientFor((r) async {
      sent = r;
      return http.Response(
        '{"id":"qa-posted-ride"}',
        201,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    final rideId = await CarpoolService(client: client).createRide(
      pickupName: 'Campus',
      pickupLat: 2,
      pickupLng: 102,
      destinationName: 'Station',
      destinationLat: 2.1,
      destinationLng: 102.1,
      departureAt: DateTime.parse('2026-12-01T18:00:00+08:00'),
      totalSeats: 3,
      pricePerSeat: 6.32,
      notes: 'QA',
    );
    final body = jsonDecode(sent.body) as Map<String, dynamic>;
    expect(body['departure_at'], '2026-12-01T10:00:00.000Z');
    expect(body['seats_remaining'], 3);
    expect(body['price_per_seat'], 6.32);
    expect(rideId, 'qa-posted-ride');
    expect(sent.url.queryParameters['select'], 'id');
  });

  for (final starting in [true, false]) {
    test(
      '${starting ? "start" : "complete"} uses only its lifecycle RPC',
      () async {
        final calls = <http.Request>[];
        final client = await driverClientFor((r) async {
          calls.add(r);
          return http.Response('', 204, request: r);
        });
        addTearDown(client.dispose);
        final service = CarpoolService(client: client);
        if (starting) {
          await service.startRide('qa-ride');
        } else {
          await service.completeRide('qa-ride');
        }
        expect(calls, hasLength(1));
        expect(
          calls.single.url.path,
          '/rest/v1/rpc/${starting ? "start" : "complete"}_carpool_ride',
        );
        expect(jsonDecode(calls.single.body), {'p_ride_id': 'qa-ride'});
      },
    );
  }
  test('lifecycle error is surfaced without fallback table writes', () async {
    var calls = 0;
    final client = await driverClientFor((r) async {
      calls++;
      return http.Response(
        '{"message":"Start the trip before completing it.","code":"P0001"}',
        400,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await expectLater(
      CarpoolService(client: client).completeRide('qa-ride'),
      throwsA(isA<CarpoolException>()),
    );
    expect(calls, 1);
  });
  test(
    'cancellation preserves open-only driver guard and detects stale state',
    () async {
      late http.Request sent;
      final client = await clientFor((r) async {
        sent = r;
        return http.Response(
          '[]',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      await expectLater(
        CarpoolService(client: client).cancelRide('qa-ride'),
        throwsA(isA<CarpoolException>()),
      );
      expect(sent.url.queryParameters['status'], 'eq.open');
      expect(sent.url.queryParameters['driver_id'], 'eq.qa-rider');
    },
  );

  test(
    'cash payment is scoped to the driver and an unpaid active booking',
    () async {
      late http.Request sent;
      final client = await clientFor((r) async {
        sent = r;
        return http.Response(
          '[{"id":"qa-booking"}]',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      await BookingService(client: client).markAsPaid('qa-booking');
      expect(sent.url.queryParameters['driver_id'], 'eq.qa-rider');
      expect(sent.url.queryParameters['payment_status'], 'eq.unpaid');
      expect(
        sent.url.queryParameters['status'],
        'in.("accepted","in_progress","completed")',
      );
    },
  );

  test(
    'carpool cash payment delegates driver ownership to the protected RPC',
    () async {
      late http.Request sent;
      final client = await clientFor((r) async {
        sent = r;
        return http.Response(
          '[{"id":"qa-booking"}]',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      await CarpoolService(client: client).markBookingAsPaid('qa-booking');
      expect(sent.url.path, '/rest/v1/rpc/confirm_carpool_cash_payment');
      expect(jsonDecode(sent.body), {'p_booking_id': 'qa-booking'});
    },
  );
}
