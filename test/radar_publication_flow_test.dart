import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/services/carpool_service.dart';
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/radar_publication_service.dart';

import 'carpool_service_test.dart' show clientFor, driverClientFor;

http.Response reply(http.Request r, Object body, [int code = 200]) =>
    http.Response(
      jsonEncode(body),
      code,
      request: r,
      headers: {'content-type': 'application/json'},
    );
void main() {
  test('carpool publishes its destination atomically with the ride', () async {
    final calls = <http.Request>[];
    final client = await driverClientFor((r) async {
      calls.add(r);
      return reply(r, {'id': 'ride'}, 201);
    });
    addTearDown(client.dispose);
    await CarpoolService(client: client).createRide(
      pickupName: 'Private route pickup',
      pickupLat: 1,
      pickupLng: 2,
      destinationName: 'Private route destination',
      destinationLat: 3,
      destinationLng: 4,
      departureAt: DateTime.utc(2027),
      totalSeats: 3,
      pricePerSeat: 4,
      radarDestinationPublic: true,
    );
    expect(calls.length, 1);
    expect(calls.single.url.path, '/rest/v1/carpool_rides');
    final body = jsonDecode(calls.single.body);
    expect(body['radar_destination_public'], true);
    expect(body.containsKey('radar_pickup_place_id'), false);
    expect(body.containsKey('radar_destination_place_id'), false);
    expect(body['pickup_name'], 'Private route pickup');
  });
  test(
    'ineligible departure cannot report a public ride as published',
    () async {
      final client = await driverClientFor(
        (r) async => throw StateError('No write expected'),
      );
      addTearDown(client.dispose);
      await expectLater(
        CarpoolService(client: client).createRide(
          pickupName: 'Pickup',
          pickupLat: 2.22,
          pickupLng: 102.45,
          destinationName: 'Destination',
          destinationLat: 2.21,
          destinationLng: 102.46,
          departureAt: DateTime.utc(2020),
          totalSeats: 3,
          pricePerSeat: 4,
          radarDestinationPublic: true,
        ),
        throwsA(isA<CarpoolException>()),
      );
    },
  );
  test(
    'Marketplace publishes selected item location in the listing insert',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((r) async {
        calls.add(r);
        return reply(r, {}, 201);
      });
      addTearDown(client.dispose);
      await MarketplaceService(client: client).createListing(
        condition: 'like_new',
        pickupName: 'Library',
        pickupLat: 2.22,
        pickupLng: 102.45,
        name: 'Book',
        price: 12,
        dealMethod: 'meetup',
        radarLocationPublic: true,
      );
      expect(calls.length, 1);
      expect(calls.single.url.path, '/rest/v1/marketplace_listings');
      expect(jsonDecode(calls.single.body)['radar_location_public'], true);
    },
  );
  test('public catalogue query only reads active approved places', () async {
    final client = await clientFor((r) async {
      expect(r.url.path, '/rest/v1/campus_radar_places');
      expect(r.url.queryParameters['active'], 'eq.true');
      return reply(r, [
        {'place_id': 'gate', 'name': 'Public gate', 'lat': 2.22, 'lng': 102.45},
      ]);
    });
    addTearDown(client.dispose);
    final places = await RadarPublicationService(client: client).places();
    expect(places.single.placeId, 'gate');
  });
  test('editing public points is restricted to source ownership', () async {
    final client = await clientFor((r) async {
      expect(r.method, 'PATCH');
      expect(r.url.queryParameters['seller_id'], 'eq.qa-rider');
      expect(jsonDecode(r.body), {'radar_meetup_place_id': 'approved-library'});
      return reply(r, []);
    });
    addTearDown(client.dispose);
    await expectLater(
      RadarPublicationService(client: client)
          .updatePoints('listing', 'listing', 'approved-library'),
      throwsStateError,
    );
  });
  test(
    'old backend reports setup problem and can recover after upgrade',
    () async {
      var ready = false;
      final calls = <String>[];
      final client = await clientFor((r) async {
        calls.add(r.url.path);
        if (r.url.path.endsWith('campus_radar_version')) {
          return ready
              ? reply(r, 4)
              : reply(r, {
                  'code': 'PGRST202',
                  'message': 'Function missing',
                }, 404);
        }
        return reply(r, []);
      });
      addTearDown(client.dispose);
      final service = CampusService(client: client);
      await expectLater(
        service.radar(2, 102, 3, 103),
        throwsA(isA<CampusRadarSetupException>()),
      );
      expect(calls, ['/rest/v1/rpc/campus_radar_version']);
      ready = true;
      expect(await service.radar(2, 102, 3, 103), isEmpty);
    },
  );
}
