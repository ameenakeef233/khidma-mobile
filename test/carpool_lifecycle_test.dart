import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/carpool_booking.dart';
import 'package:fyptest/pages/carpool_ride_detail_page.dart';
import 'package:fyptest/services/carpool_service.dart';
import 'package:fyptest/pages/my_activity_page.dart';
import 'package:fyptest/widgets/carpool_leave_confirmation.dart';

final now = DateTime.utc(2026, 11, 25);
CarpoolRide ride(String status) => CarpoolRide(
  id: 'ride',
  driverId: 'driver',
  pickupName: 'Campus',
  pickupLat: 0,
  pickupLng: 0,
  destinationName: 'Station',
  departureAt: now.add(const Duration(days: 365)),
  totalSeats: 3,
  seatsRemaining: status == 'full' ? 0 : 2,
  pricePerSeat: 6.32,
  status: status,
  createdAt: now,
);
CarpoolBooking booking(String status, {String payment = 'unpaid'}) =>
    CarpoolBooking(
      id: 'booking',
      rideId: 'ride',
      riderId: 'rider',
      seatsRequested: 1,
      status: status,
      paymentStatus: payment,
      createdAt: now,
    );

class FixtureService extends CarpoolService {
  FixtureService(this.current, {this.passenger, this.owned = false});
  CarpoolRide current;
  CarpoolBooking? passenger;
  final bool owned;
  @override
  Stream<List<CarpoolRide>> watchMyRidesAsDriver() =>
      Stream.value(owned ? [current] : []);
  final bookingChanges = StreamController<List<CarpoolBooking>>.broadcast();
  @override
  Stream<List<CarpoolBooking>> watchMyBookingsAsRider() async* {
    yield [?passenger];
    yield* bookingChanges.stream;
  }

  final changes = StreamController<CarpoolRide?>.broadcast();
  int starts = 0, completions = 0;
  @override
  Stream<CarpoolRide?> watchRide(String id) async* {
    yield current;
    yield* changes.stream;
  }

  @override
  Stream<List<CarpoolBooking>> watchBookingsForRide(String id) async* {
    yield [];
    yield* bookingChanges.stream;
  }

  @override
  Stream<CarpoolBooking?> watchMyBookingForRide(String id) async* {
    yield passenger;
    yield* bookingChanges.stream.map(
      (bookings) =>
          bookings.where((booking) => booking.rideId == id).firstOrNull,
    );
  }

  @override
  Future<void> startRide(String id) async {
    starts++;
    current = ride('in_progress');
    changes.add(current);
  }

  @override
  Future<void> completeRide(String id) async {
    completions++;
    current = ride('completed');
    changes.add(current);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => call.method == 'getAll' ? <String, Object>{} : true,
        );
    await Supabase.initialize(
      url: 'https://qa.invalid',
      publishableKey: 'test-key',
      httpClient: MockClient(
        (r) async => http.Response(
          '[]',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        ),
      ),
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  test('join and leave eligibility preserve existing restrictions', () {
    for (final status in [
      'open',
      'full',
      'in_progress',
      'completed',
      'cancelled',
    ]) {
      final r = ride(status);
      expect(r.canStart, ['open', 'full'].contains(status));
      expect(r.canComplete, status == 'in_progress');
      expect(r.canJoin(now), status == 'open');
      expect(
        r.canLeave('accepted', 'unpaid', now),
        ['open', 'full'].contains(status),
      );
      expect(r.canLeave('accepted', 'paid', now), false);
      expect(r.canLeave('pending', 'unpaid', now), false);
      expect(
        r.canLeave(
          'accepted',
          'unpaid',
          r.departureAt.subtract(const Duration(hours: 1)),
        ),
        false,
      );
    }
    expect(ride('in_progress').journeyStatus('accepted'), 'in_progress');
    expect(ride('completed').journeyStatus('completed'), 'completed');
    expect(ride('completed').journeyStatus('rejected'), 'rejected');
  });
  test('3 PM departure uses exact five- and fifteen-minute boundaries', () {
    final departure = DateTime.utc(2026, 12, 3, 15);
    final r = CarpoolRide(
      id: 'boundary',
      driverId: 'driver',
      pickupName: 'Campus',
      pickupLat: 0,
      pickupLng: 0,
      destinationName: 'Station',
      departureAt: departure,
      totalSeats: 1,
      seatsRemaining: 1,
      pricePerSeat: 6.32,
      status: 'open',
      createdAt: now,
    );
    for (final minute in [0, 44, 45, 50, 54]) {
      expect(r.canJoin(DateTime.utc(2026, 12, 3, 14, minute)), true);
    }
    expect(r.canJoin(DateTime.utc(2026, 12, 3, 14, 54, 59)), true);
    expect(r.canJoin(DateTime.utc(2026, 12, 3, 14, 55)), false);
    expect(r.canJoin(DateTime.utc(2026, 12, 3, 14, 59)), false);
    expect(r.isLateCancellation(DateTime.utc(2026, 12, 3, 14, 44, 59)), false);
    expect(r.isLateCancellation(DateTime.utc(2026, 12, 3, 14, 45)), true);
    expect(r.isLateCancellation(DateTime.utc(2026, 12, 3, 14, 50)), true);
    expect(r.isLateCancellation(DateTime.utc(2026, 12, 3, 14, 54)), true);
    expect(r.isLateCancellation(DateTime.utc(2026, 12, 3, 14, 55)), true);
    expect(r.isLateCancellation(DateTime.utc(2026, 12, 3, 14, 59)), true);
    expect(
      r.canLeave(
        'accepted',
        'unpaid',
        departure.add(const Duration(minutes: 1)),
      ),
      false,
    );
    expect(r.canLeave('accepted', 'paid', departure), false);
    expect(
      ride('in_progress').canLeave('accepted', 'unpaid', departure),
      false,
    );
  });
  testWidgets('late leave dialog requires explicit confirmation', (
    tester,
  ) async {
    final results = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: TextButton(
                onPressed: () async =>
                    results.add(await confirmCarpoolLeave(context, late: true)),
                child: const Text('Leave'),
              ),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('Late Cancellation'), findsOneWidget);
    expect(find.text('Keep Booking'), findsOneWidget);
    expect(find.text('Leave Carpool'), findsOneWidget);
    await tester.tap(find.text('Keep Booking'));
    await tester.pumpAndSettle();
    expect(results, [false]);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave Carpool'));
    await tester.pumpAndSettle();
    expect(results, [false, true]);
  });
  testWidgets(
    'driver starts full ride then completes without restart controls',
    (tester) async {
      final payload = base64Url
          .encode(utf8.encode(jsonEncode({'exp': 4102444800, 'sub': 'driver'})))
          .replaceAll('=', '');
      await Supabase.instance.client.auth.recoverSession(
        jsonEncode({
          'access_token': 'e30.$payload.synthetic',
          'refresh_token': 'synthetic',
          'token_type': 'bearer',
          'expires_in': 3600,
          'user': {
            'id': 'driver',
            'app_metadata': {},
            'user_metadata': {'khidma_mode': 'driver'},
            'aud': 'authenticated',
            'created_at': '2026-01-01T00:00:00Z',
          },
        }),
      );
      tester.view.physicalSize = const Size(1000, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = FixtureService(ride('full'));
      await tester.pumpWidget(
        MaterialApp(
          home: CarpoolRideDetailPage(rideId: 'ride', carpoolService: service),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Edit ride'), findsNothing);
      await tester.tap(find.text('Start trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Start Trip').last);
      await tester.pumpAndSettle();
      expect(service.starts, 1);
      expect(find.text('Complete trip'), findsOneWidget);
      expect(find.text('Start trip'), findsNothing);
      expect(find.text('Cancel ride'), findsNothing);
      await tester.tap(find.text('Complete trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Complete Trip').last);
      await tester.pumpAndSettle();
      expect(service.completions, 1);
      expect(find.text('Completed'), findsWidgets);
      expect(find.text('Complete trip'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await service.changes.close();
      await tester.runAsync(
        () => Supabase.instance.client.auth.signOut(scope: SignOutScope.local),
      );
    },
  );
  testWidgets(
    'completed passenger retains payment and chat without joining or leaving',
    (tester) async {
      final service = FixtureService(
        CarpoolRide.fromMap({
          'id': 'ride',
          'driver_id': 'another-driver',
          'status': 'completed',
          'departure_at': now.toIso8601String(),
          'created_at': now.toIso8601String(),
        }),
        passenger: booking('completed'),
      );
      tester.view.physicalSize = const Size(1000, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: CarpoolRideDetailPage(rideId: 'ride', carpoolService: service),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Completed'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Pay now'), findsOneWidget);
      expect(find.text('Chat with driver'), findsOneWidget);
      expect(find.text('Join 1 seat'), findsNothing);
      expect(find.text('Leave carpool'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await service.changes.close();
    },
  );
  testWidgets(
    'completed unpaid journey stays visible under Payment needed until paid',
    (tester) async {
      final service = FixtureService(
        ride('in_progress'),
        passenger: booking('accepted'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CarpoolActivityTab(service: service)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Passenger · In progress'), findsOneWidget);
      expect(find.text('Past'), findsNothing);
      service.current = ride('completed');
      service.passenger = booking('completed');
      service.changes.add(service.current);
      service.bookingChanges.add([service.passenger!]);
      await tester.pumpAndSettle();
      expect(find.text('Payment needed'), findsOneWidget);
      expect(find.text('Passenger · Completed'), findsOneWidget);
      expect(find.textContaining('Unpaid'), findsOneWidget);
      expect(find.text('RM 6.32'), findsOneWidget);
      service.passenger = booking('completed', payment: 'paid');
      service.bookingChanges.add([service.passenger!]);
      await tester.pumpAndSettle();
      expect(find.text('Payment needed'), findsNothing);
      expect(find.text('Past'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await service.changes.close();
      await service.bookingChanges.close();
    },
  );
  testWidgets(
    'driver-owned completed ride remains in Profile carpool history',
    (tester) async {
      final service = FixtureService(ride('completed'), owned: true);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CarpoolActivityTab(service: service)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Past'), findsOneWidget);
      expect(find.text('Driver ride · Completed'), findsOneWidget);
      expect(find.textContaining('seats'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await service.changes.close();
      await service.bookingChanges.close();
    },
  );
  testWidgets('accepted passenger booking follows cancelled parent into Past', (
    tester,
  ) async {
    final service = FixtureService(
      ride('cancelled'),
      passenger: booking('accepted'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CarpoolActivityTab(service: service)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Past'), findsOneWidget);
    expect(find.text('Passenger · Cancelled'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await service.changes.close();
    await service.bookingChanges.close();
  });
}
