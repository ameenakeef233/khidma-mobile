import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/transportpage.dart';

import 'support/fake_google_maps.dart';

void main() {
  final routeRequests = <Map<String, dynamic>>[];
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => call.method == 'getAll' ? <String, Object>{} : true,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter.baseflow.com/geolocator'),
          (call) async => false,
        );
    await Supabase.initialize(
      url: 'https://qa.invalid',
      publishableKey: 'test-key',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
      httpClient: MockClient((request) async {
        Object response = <Object>[];
        if (request.url.path == '/rest/v1/transport_bookings') {
          response = [
            {
              'id': 'waiting-ride',
              'rider_id': 'rider',
              'driver_id': null,
              'pickup_name': 'Campus',
              'pickup_lat': 2.22,
              'pickup_lng': 102.45,
              'destination_name': 'Station',
              'destination_lat': 2.25,
              'destination_lng': 102.48,
              'fare': 8,
              'distance_km': 8,
              'status': 'finding_driver',
              'payment_status': 'unpaid',
              'scheduled_at': '2027-01-01T12:00:00Z',
            },
          ];
        }
        if (request.url.path == '/functions/v1/compute-route') {
          routeRequests.add(jsonDecode(request.body) as Map<String, dynamic>);
          response = {
            'distanceKm': 8,
            'duration': '600s',
            'encodedPolyline': '_rpLowhpR_vJnzDnzD_vJ',
          };
        }
        return http.Response(
          jsonEncode(response),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());

  testWidgets(
    'active ride shows the booked road route before a driver is assigned or located',
    (tester) async {
      useFakeGoogleMaps();
      await tester.pumpWidget(const MaterialApp(home: TransportPage()));
      for (var frame = 0; frame < 4; frame++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      final map = tester.widget<GoogleMap>(find.byType(GoogleMap));
      expect(map.markers, hasLength(2));
      expect(map.polylines.single.points, [
        const LatLng(2.22, 102.45),
        const LatLng(2.28, 102.42),
        const LatLng(2.25, 102.48),
      ]);
      expect(routeRequests, hasLength(1));
      expect(routeRequests.single, {
        'origin': {'latitude': 2.22, 'longitude': 102.45},
        'destination': {'latitude': 2.25, 'longitude': 102.48},
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 12));
      await tester.runAsync(() async {
        await Supabase.instance.client.removeAllChannels();
        await Supabase.instance.client.realtime.disconnect();
      });
      await tester.pump();
    },
  );
}
