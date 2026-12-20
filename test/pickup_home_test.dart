import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/homepage.dart';
import 'package:fyptest/services/radar_publication_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/radar_public_place_fields.dart';

import 'carpool_service_test.dart' show clientFor, driverClientFor;
import 'radar_publication_flow_test.dart' show reply;

void main() {
  late SupabaseClient pickerClient;
  setUpAll(() async {
    pickerClient = await clientFor(
      (r) async => reply(r, [
        {
          'place_id': 'gate',
          'name': 'UiTM Jasin main entrance',
          'lat': 2.2213407,
          'lng': 102.4531015,
        },
      ]),
    );
  });
  tearDownAll(() => pickerClient.dispose());
  testWidgets(
    'public carpool chooser contains pickup only and returns its verified coordinates',
    (tester) async {
      String? selected;
      RadarPublicPlace? place;
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: Scaffold(
            body: RadarPublicPlaceFields(
              carpool: true,
              service: RadarPublicationService(client: pickerClient),
              onChanged: (id) => selected = id,
              onPlaceSelected: (p) => place = p,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Public pickup point'), findsOneWidget);
      expect(find.text('Public destination for Radar'), findsNothing);
      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('UiTM Jasin main entrance').last);
      await tester.pumpAndSettle();
      expect(selected, 'gate');
      expect(place!.latitude, 2.2213407);
      expect(place!.longitude, 102.4531015);
    },
  );

  test('public pickup edits recalculate the booking and preserve owner/seat guards', () async {
    var routes = 0;
    final client = await driverClientFor((r) async {
      if (r.url.path.endsWith('/campus_radar_places'))
        return reply(r, [
          {
            'place_id': 'gate',
            'name': 'Public gate',
            'lat': 2.2213407,
            'lng': 102.4531015,
          },
        ]);
      if (r.url.path.endsWith('/compute-route')) {
        routes++;
        return reply(r, {
          'distanceKm': 2.0,
          'duration': '120s',
          'encodedPolyline': '',
        });
      }
      expect(r.url.queryParameters['driver_id'], 'eq.qa-rider');
      if (r.method == 'GET')
        return reply(r, {
          'id': 'ride',
          'driver_id': 'qa-rider',
          'pickup_name': 'Old public pickup',
          'pickup_lat': 2.22,
          'pickup_lng': 102.45,
          'destination_name': 'Existing destination',
          'destination_lat': 2.224,
          'destination_lng': 102.457,
          'departure_at': DateTime.now()
              .add(const Duration(hours: 2))
              .toIso8601String(),
          'total_seats': 3,
          'seats_remaining': 3,
          'price_per_seat': 2,
          'status': 'open',
          'created_at': '2026-12-01T00:00:00Z',
        });
      expect(r.method, 'PATCH');
      expect(r.body, contains('"radar_destination_place_id":null'));
      expect(r.body, contains('"radar_pickup_place_id":"gate"'));
      expect(r.body, contains('"pickup_lat":2.2213407'));
      expect(r.body, contains('"destination_name":"Existing destination"'));
      expect(r.url.queryParameters['seats_remaining'], 'eq.3');
      return reply(r, [
        {'id': 'ride'},
      ]);
    });
    addTearDown(client.dispose);
    await RadarPublicationService(client: client)
        .updatePoints('carpool', 'ride', 'gate');
    expect(routes, 1);
  });

  for (final size in [const Size(320, 700), const Size(390, 844)]) {
    testWidgets(
      'Home task shortcuts fit $size and route separately from service browsing',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final opened = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: KhidmaTheme.light(),
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(1.4),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: HomeActionPanel(
                    onActivity: () => opened.add('activity'),
                    onExplore: () => opened.add('explore'),
                    onDriverHub: () => opened.add('driver'),
                    onHelp: () => opened.add('help'),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.text('Ride'), findsNothing);
        expect(find.text('Carpool'), findsNothing);
        expect(find.text('Delivery'), findsNothing);
        expect(find.text('Marketplace'), findsNothing);
        await tester.tap(find.text('My Activity'));
        await tester.tap(find.text('Driver Hub'));
        await tester.ensureVisible(find.text('Open Explore'));
        await tester.tap(find.text('Open Explore'));
        await tester.ensureVisible(find.text('Booking help'));
        await tester.tap(find.text('Booking help'));
        expect(opened, ['activity', 'driver', 'explore', 'help']);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
