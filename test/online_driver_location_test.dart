import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/services/booking_service.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/delivery_service.dart';
import 'package:fyptest/services/driver_status_service.dart';
import 'package:fyptest/widgets/app_banner_host.dart';
import 'package:fyptest/widgets/driver_location_broadcaster.dart';

import 'carpool_service_test.dart' show driverClientFor;
import 'job_discovery_test.dart' show NoNotifications;

Position point(double latitude) => Position(
  latitude: latitude,
  longitude: 102.4456,
  timestamp: DateTime.now(),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

class RecordingStatus implements DriverStatusService {
  final points = <double>[];
  @override
  Future<void> updateMyLocation(double latitude, double longitude) async {
    points.add(latitude);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class ManualUpdates extends CampusService {
  ManualUpdates(SupabaseClient client, this.events)
    : super(client: client, invalidations: events.stream);
  final StreamController<void> events;
  @override
  void notifyChanges() => events.add(null);
}

void main() {
  testWidgets('online location continues while waiting without active jobs', (
    tester,
  ) async {
    final status = RecordingStatus();
    var reads = 0;
    Widget screen(bool enabled) => MaterialApp(
      home: DriverLocationBroadcaster(
        enabled: enabled,
        service: status,
        positionReader: () async {
          reads++;
          return point(2.2737);
        },
        child: const Text('Waiting for requests'),
      ),
    );
    await tester.pumpWidget(screen(false));
    expect(reads, 0);
    await tester.pumpWidget(screen(true));
    await tester.pump();
    expect(status.points, [2.2737]);
    await tester.pump(const Duration(seconds: 15));
    expect(status.points, [2.2737, 2.2737]);
    await tester.pumpWidget(screen(false));
    await tester.pump(const Duration(seconds: 30));
    expect(reads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a stalled GPS read times out and the next heartbeat retries', (
    tester,
  ) async {
    final status = RecordingStatus();
    final stalled = Completer<Position>();
    var reads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DriverLocationBroadcaster(
          service: status,
          positionReader: () => ++reads == 1
              ? stalled.future
              : Future.value(point(2.2737)),
          child: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 10));
    expect(status.points, isEmpty);
    await tester.pump(const Duration(seconds: 5));
    expect(reads, 2);
    expect(status.points, [2.2737]);
    stalled.complete(point(9));
    await tester.pump();
    expect(status.points, [2.2737]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('going offline discards GPS requested before the switch', (
    tester,
  ) async {
    final status = RecordingStatus();
    final oldRead = Completer<Position>();
    var reads = 0;
    Widget screen(bool enabled) => MaterialApp(
      home: DriverLocationBroadcaster(
        enabled: enabled,
        service: status,
        positionReader: () => ++reads == 1
            ? oldRead.future
            : Future.value(point(2.2737)),
        child: const SizedBox.shrink(),
      ),
    );
    await tester.pumpWidget(screen(true));
    await tester.pumpWidget(screen(false));
    await tester.pumpWidget(screen(true));
    await tester.pump();
    oldRead.complete(point(9));
    await tester.pump();
    expect(status.points, [2.2737]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('returning to the app immediately refreshes online location', (
    tester,
  ) async {
    final status = RecordingStatus();
    final binding = tester.binding;
    addTearDown(
      () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        home: DriverLocationBroadcaster(
          service: status,
          positionReader: () async => point(2.2737),
          child: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pump();
    expect(status.points, hasLength(1));
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 30));
    expect(status.points, hasLength(1));
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(status.points, hasLength(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final succeeds in [false, true]) {
    test('location refresh invalidates feeds only after success: $succeeds', () async {
      final events = StreamController<void>.broadcast(sync: true);
      addTearDown(events.close);
      final client = await driverClientFor(
        (request) async => http.Response(
          succeeds
              ? ''
              : jsonEncode({'code': '42501', 'message': 'Access denied'}),
          succeeds ? 204 : 403,
          headers: {'content-type': 'application/json'},
          request: request,
        ),
      );
      addTearDown(client.dispose);
      var changes = 0;
      final sub = events.stream.listen((_) => changes++);
      addTearDown(sub.cancel);
      final service = DriverStatusService(
        client: client,
        updates: ManualUpdates(client, events),
      );
      await service.updateMyLocation(2.2737, 102.4456);
      expect(changes, succeeds ? 1 : 0);
    });
  }

  for (final table in ['transport_bookings', 'delivery_requests']) {
    testWidgets('$table first offer appears after online GPS is published', (
      tester,
    ) async {
      const locationChannel = MethodChannel('flutter.baseflow.com/geolocator');
      var gpsReads = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        locationChannel,
        (call) async {
          if (call.method == 'getCurrentPosition') {
            gpsReads++;
            return point(2.2737).toJson();
          }
          throw MissingPluginException(call.method);
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(locationChannel, null),
      );
      final events = StreamController<void>.broadcast();
      addTearDown(events.close);
      var freshLocation = false, online = false;
      final client = (await tester.runAsync(
        () => driverClientFor((request) async {
          dynamic body;
          if (request.url.path.endsWith('/profiles')) {
            if (request.method == 'PATCH') {
              final coordinates = jsonDecode(request.body) as Map;
              freshLocation = coordinates['current_lat'] == 2.2737;
              return http.Response('', 204, request: request);
            }
            body = {'is_active': online};
          } else if (request.url.path.endsWith('/social_rank')) {
            body = <String, dynamic>{};
          } else {
            body = request.url.path.endsWith('/$table') && freshLocation
                ? [
                    {
                      'id': 'first-offer',
                      'rider_id': 'customer',
                      'status': 'finding_driver',
                      'pickup_name': 'Nearby campus pickup',
                      'destination_name': 'Residence',
                      'scheduled_at': '2026-12-30T12:00:00Z',
                      'created_at': '2026-12-30T12:00:00Z',
                    },
                  ]
                : [];
          }
          return http.Response(
            jsonEncode(body),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      ))!;
      addTearDown(client.dispose);
      final updates = ManualUpdates(client, events);
      await tester.pumpWidget(
        MaterialApp(
          home: AppBannerHost(
            isDriver: true,
            bookingService: BookingService(client: client, updates: updates),
            deliveryService: DeliveryService(client: client, updates: updates),
            statusService: DriverStatusService(client: client, updates: updates),
            notificationService: NoNotifications(client),
            child: const Scaffold(body: Text('No active jobs')),
          ),
        ),
      );
      await tester.pump();
      expect(gpsReads, 0);
      expect(find.text('ACCEPT'), findsNothing);
      online = true;
      await tester.pump(const Duration(seconds: 5));
      // The platform channel and mocked HTTP requests finish before refresh.
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(freshLocation, isTrue);
      expect(find.text('ACCEPT'), findsOneWidget);
      expect(find.text('Nearby campus pickup'), findsOneWidget);
      online = false;
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 350));
      final readsAtOffline = gpsReads;
      await tester.pump(const Duration(seconds: 30));
      expect(gpsReads, readsAtOffline);
      expect(find.text('ACCEPT'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
