import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SignOutScope;
import 'package:http/http.dart' as http;
import 'package:fyptest/services/app_mode_service.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/services/booking_service.dart';
import 'package:fyptest/services/carpool_service.dart';
import 'package:fyptest/services/delivery_service.dart';
import 'package:fyptest/services/driver_status_service.dart';
import 'package:fyptest/services/marketplace_service.dart';

import 'carpool_service_test.dart' show clientFor, driverClientFor;

http.Response reply(http.Request request, Object value, [int status = 200]) =>
    http.Response(
      jsonEncode(value),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );

Object updatedUser(http.Request request) => {
  'id': 'qa-rider',
  'aud': 'authenticated',
  'app_metadata': <String, Object>{},
  'user_metadata': jsonDecode(request.body)['data'],
  'created_at': '2026-01-01T00:00:00Z',
};

void main() {
  test(
    'one approved account switches both ways without changing its role',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((request) async {
        calls.add(request);
        if (request.method == 'GET') return reply(request, {'role': 2});
        if (request.method == 'PUT') {
          return reply(request, updatedUser(request));
        }
        expect(jsonDecode(request.body), {'is_active': false});
        return reply(request, <Object>[]);
      });
      addTearDown(client.dispose);
      final mode = AppModeService(client: client);
      addTearDown(mode.dispose);
      await mode.load();
      expect(mode.canDrive, true);
      expect(mode.mode, AppMode.normal);
      calls.clear();
      await mode.switchTo(AppMode.driver);
      expect(mode.mode, AppMode.driver);
      expect(client.auth.currentUser!.id, 'qa-rider');
      expect(calls.map((r) => r.method), ['GET', 'PUT']);
      expect(jsonDecode(calls.last.body)['data'], {'khidma_mode': 'driver'});
      calls.clear();
      await mode.switchTo(AppMode.normal);
      expect(mode.mode, AppMode.normal);
      expect(mode.canDrive, true);
      expect(calls.map((r) => r.method), ['GET', 'PATCH', 'PUT']);
      expect(jsonDecode(calls[1].body), {'is_active': false});
      expect(jsonDecode(calls.last.body)['data'], {'khidma_mode': 'normal'});
      expect(calls.any((r) => r.body.contains('"role"')), false);
      // Recreating the controller restores the saved account preference.
      final restored = AppModeService(client: client);
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.mode, AppMode.normal);
      expect(restored.canDrive, true);
    },
  );

  test(
    'driver preference restores without automatically going online',
    () async {
      final calls = <http.Request>[];
      final client = await driverClientFor((request) async {
        calls.add(request);
        return reply(request, {'role': 2});
      });
      addTearDown(client.dispose);
      final mode = AppModeService(client: client);
      addTearDown(mode.dispose);
      await mode.load();
      expect(mode.mode, AppMode.driver);
      expect(calls, hasLength(1));
      expect(calls.single.method, 'GET');
      await client.auth.signOut(scope: SignOutScope.local);
      await mode.load();
      expect(mode.canDrive, false);
      expect(mode.mode, AppMode.normal);
    },
  );

  test('unapproved account cannot enter driver mode or write a role', () async {
    final calls = <http.Request>[];
    final client = await clientFor((request) async {
      calls.add(request);
      return reply(request, {'role': 1});
    });
    addTearDown(client.dispose);
    final mode = AppModeService(client: client);
    addTearDown(mode.dispose);
    await mode.load();
    await expectLater(
      mode.switchTo(AppMode.driver),
      throwsA(isA<AppModeException>()),
    );
    expect(mode.canDrive, false);
    expect(mode.mode, AppMode.normal);
    expect(mode.switching, false);
    expect(calls.every((r) => r.method == 'GET'), true);
  });

  test(
    'failed save keeps previous mode and releases switching state',
    () async {
      final client = await driverClientFor((request) async {
        if (request.method == 'GET') return reply(request, {'role': 2});
        if (request.method == 'PUT') {
          return reply(request, {'message': 'Save failed'}, 500);
        }
        return reply(request, <Object>[]);
      });
      addTearDown(client.dispose);
      final mode = AppModeService(client: client);
      addTearDown(mode.dispose);
      await mode.load();
      await expectLater(mode.switchTo(AppMode.normal), throwsA(anything));
      expect(mode.mode, AppMode.driver);
      expect(mode.switching, false);
    },
  );

  test('normal mode rejects job actions before any network mutation', () async {
    final client = await clientFor(
      (_) async => throw StateError('No request expected'),
    );
    addTearDown(client.dispose);
    await expectLater(
      BookingService(client: client).acceptBooking('job'),
      throwsA(isA<BookingException>()),
    );
    await expectLater(
      BookingService(client: client).startTrip('job'),
      throwsA(isA<BookingException>()),
    );
    await expectLater(
      DeliveryService(client: client).acceptRequest('job'),
      throwsA(isA<DeliveryException>()),
    );
    await expectLater(
      DriverStatusService(client: client).setActive(true),
      throwsA(isA<DriverStatusException>()),
    );
    await expectLater(
      CarpoolService(client: client).createRide(
        pickupName: 'Campus',
        pickupLat: 2,
        pickupLng: 102,
        destinationName: 'Town',
        destinationLat: 2.1,
        destinationLng: 102.1,
        departureAt: DateTime.utc(2027),
        totalSeats: 3,
        pricePerSeat: 4,
      ),
      throwsA(isA<CarpoolException>()),
    );
  });

  test(
    'driver mode blocks customer bookings and selling before network calls',
    () async {
      final client = await driverClientFor(
        (_) async => throw StateError('No request expected'),
      );
      addTearDown(client.dispose);
      await expectLater(
        BookingService(client: client).createBooking(
          pickupName: 'Campus',
          pickupLat: 2,
          pickupLng: 102,
          destinationName: 'Town',
          destinationLat: 2.1,
          destinationLng: 102.1,
          distanceKm: 3,
          fare: 5,
          scheduledAt: DateTime.utc(2027),
        ),
        throwsA(isA<BookingException>()),
      );
      await expectLater(
        DeliveryService(client: client).createRequest(
          pickupName: 'Shop',
          pickupLat: 2,
          pickupLng: 102,
          destinationName: 'Campus',
          destinationLat: 2.1,
          destinationLng: 102.1,
          category: 'food',
          instructions: 'Lunch',
          distanceKm: 3,
          fare: 5,
        ),
        throwsA(isA<DeliveryException>()),
      );
      await expectLater(
        CarpoolService(client: client).requestBooking(rideId: 'ride', seats: 1),
        throwsA(isA<CarpoolException>()),
      );
      await expectLater(
        MarketplaceService(client: client).markAsSold('listing'),
        throwsA(isA<MarketplaceException>()),
      );
      await expectLater(
        MarketplaceService(client: client).createListing(
          name: 'Book',
          price: 5,
          dealMethod: 'meetup',
          condition: 'like_new',
        ),
        throwsA(isA<MarketplaceException>()),
      );
    },
  );

  for (final driver in [false, true]) {
    test(
      'marketplace purchase is available in ${driver ? "Driver" : "Normal"} mode',
      () async {
        final client = await clientFor((request) async {
          expect(
            request.url.path,
            '/rest/v1/rpc/get_or_create_marketplace_order',
          );
          return reply(request, 'order-id');
        }, driverMode: driver);
        addTearDown(client.dispose);
        expect(
          await MarketplaceService(client: client).getOrCreateOrder(
            listingId: 'listing',
            sellerId: 'another-user',
            amount: 20,
          ),
          'order-id',
        );
      },
    );
  }
  for (final driver in [false, true]) {
    test(
      'marketplace delivery checkout works in ${driver ? "Driver" : "Normal"} mode',
      () async {
        final client = await clientFor((request) async {
          expect(
            request.url.path,
            '/rest/v1/rpc/create_marketplace_delivery_order',
          );
          return reply(request, {
            'orderId': 'order',
            'deliveryRequestId': 'delivery',
          });
        }, driverMode: driver);
        addTearDown(client.dispose);
        final result = await MarketplaceService(client: client)
            .createDeliveryOrder(
              listing: MarketplaceListing(
                id: 'listing',
                sellerId: 'another-user',
                name: 'Book',
                price: 25,
                status: 'available',
                dealMethod: 'delivery',
                pickupLat: 2,
                pickupLng: 102,
                createdAt: DateTime.utc(2026),
              ),
              destinationName: 'Campus',
              destinationLat: 2,
              destinationLng: 103,
              distanceKm: 5,
              deliveryFare: 4.5,
            );
        expect(result['orderId'], 'order');
        expect(result['deliveryRequestId'], 'delivery');
      },
    );
  }
}
