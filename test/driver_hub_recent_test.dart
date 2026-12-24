import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/carpool_booking.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/models/transport_booking.dart';
import 'package:fyptest/pages/driver_jobs_page.dart';
import 'package:fyptest/pages/my_activity_page.dart';
import 'package:fyptest/services/app_mode_service.dart';
import 'package:fyptest/widgets/active_service_cards.dart';
import 'package:fyptest/widgets/home_active_dashboard.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/notifications_button.dart';

import 'app_mode_test.dart' show reply;
import 'carpool_service_test.dart' show driverClientFor;
import 'work_navigation_test.dart'
    show SoloFixture, DeliveryFixture, CarpoolFixture, StatusFixture;

final reference = DateTime.utc(2026, 12, 23, 12);
TransportBooking request(String id, int minute) => TransportBooking.fromMap({
  'id': id,
  'rider_id': 'customer',
  'pickup_name': id,
  'destination_name': 'Campus',
  'status': 'finding_driver',
  'fare': 8,
  'scheduled_at': '2030-12-23T12:00:00Z',
  'created_at': reference.add(Duration(minutes: minute)).toIso8601String(),
});
DeliveryRequest delivery(String id, int minute) => DeliveryRequest.fromMap({
  'id': id,
  'rider_id': 'customer',
  'pickup_name': id,
  'destination_name': 'Campus',
  'status': 'finding_driver',
  'category': 'parcel',
  'fare': 5,
  'created_at': reference.add(Duration(minutes: minute)).toIso8601String(),
});
CarpoolRide ride(String status) => CarpoolRide.fromMap({
  'id': 'carpool',
  'driver_id': 'driver',
  'pickup_name': 'Campus',
  'destination_name': 'Station',
  'status': status,
  'total_seats': 3,
  'seats_remaining': 1,
  'departure_at': reference.subtract(const Duration(days: 2)).toIso8601String(),
  'created_at': reference.toIso8601String(),
});

class RecentSolo extends SoloFixture {
  RecentSolo(super.client);
  List<TransportBooking> rows = [
    request('older-ride', 0),
    request('middle-ride', 2),
  ];
  final changes = StreamController<List<TransportBooking>>.broadcast();
  @override
  Stream<List<TransportBooking>> watchAvailableBookings() async* {
    yield rows;
    yield* changes.stream;
  }
}

class RecentDelivery extends DeliveryFixture {
  RecentDelivery(super.client);
  List<DeliveryRequest> rows = [delivery('newest-delivery', 3)];
  final changes = StreamController<List<DeliveryRequest>>.broadcast();
  @override
  Stream<List<DeliveryRequest>> watchAvailableRequests() async* {
    yield rows;
    yield* changes.stream;
  }
}

void main() {
  test('all services sort by creation time instead of their scheduled destination time', () {
    final jobs = <Object>[
      request('planned-future', -1),
      ride('open'),
      delivery('recent', 4),
    ];
    final sorted = newestDriverJobs(jobs);
    expect(sorted, [jobs[2], jobs[1], jobs[0]]);
    expect(jobs.first, isA<TransportBooking>());
    expect(
      driverJobCreatedAt(request('parsed', 2)),
      reference.add(const Duration(minutes: 2)),
    );
    expect(
      newestDriverJobs([delivery('tie', 0), ride('open')]).first,
      isA<CarpoolRide>(),
    );
  });

  test('carpool stays active across departure for the driver, passenger and activity history', () {
    final booking = CarpoolBooking(
      id: 'booking',
      rideId: 'carpool',
      riderId: 'rider',
      seatsRequested: 1,
      status: 'accepted',
      paymentStatus: 'paid',
      createdAt: reference,
    );
    for (final status in ['open', 'full', 'in_progress']) {
      final current = ride(status);
      expect(current.isManageable(reference), isTrue);
      expect(activeDriverCarpool([current], 'driver', reference), [current]);
      expect(
        driverCarpoolMatchesStage(current, DriverJobStage.active, reference),
        isTrue,
      );
      expect(
        driverCarpoolMatchesStage(current, DriverJobStage.history, reference),
        isFalse,
      );
      expect(isActiveCarpoolBooking(booking, current, now: reference), isTrue);
      expect(
        carpoolActivityStatus(booking, current, reference),
        isNot('expired'),
      );
      expect(current.canJoin(reference), isFalse);
    }
    for (final status in ['completed', 'cancelled', 'expired']) {
      final current = ride(status);
      expect(current.isManageable(reference), isFalse);
      expect(
        driverCarpoolMatchesStage(current, DriverJobStage.history, reference),
        isTrue,
      );
      expect(isActiveCarpoolBooking(booking, current, now: reference), isFalse);
      expect(carpoolActivityStatus(booking, current, reference), status);
    }
  });

  testWidgets(
    'All merges newest jobs, reacts to updates, and retries one failed service independently',
    (tester) async {
      final client = (await tester.runAsync(
        () => driverClientFor((r) async => reply(r, {'role': 2})),
      ))!;
      addTearDown(client.dispose);
      final mode = AppModeService(client: client);
      addTearDown(mode.dispose);
      await tester.runAsync(mode.load);
      final solo = RecentSolo(client), deliveries = RecentDelivery(client);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await solo.changes.close();
        await deliveries.changes.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: DriverJobsPage(
            modeService: mode,
            bookingService: solo,
            deliveryService: deliveries,
            carpoolService: CarpoolFixture(client),
            driverStatusService: StatusFixture(client),
            trackLocation: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<AppBar>(find.byType(AppBar)).actions, isEmpty);
      expect(find.byType(NotificationsButton), findsNothing);
      expect(find.text('Earnings'), findsNothing);
      expect(find.text('Community'), findsNothing);
      expect(find.byTooltip('Job handovers'), findsNothing);
      Finder card(String kind, String id) =>
          find.byKey(ValueKey('all-job-$kind:$id'));
      expect(
        tester.getTopLeft(card('delivery', 'newest-delivery')).dy,
        lessThan(tester.getTopLeft(card('transport', 'middle-ride')).dy),
      );
      expect(
        tester.getTopLeft(card('transport', 'middle-ride')).dy,
        lessThan(tester.getTopLeft(card('transport', 'older-ride')).dy),
      );
      solo.rows = [request('arrived-now', 5)];
      solo.changes.add(solo.rows);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(card('transport', 'arrived-now')).dy,
        lessThan(tester.getTopLeft(card('delivery', 'newest-delivery')).dy),
      );
      solo.changes.addError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(card('delivery', 'newest-delivery'), findsOneWidget);
      expect(card('transport', 'arrived-now'), findsNothing);
      await tester.tap(find.text('Couldn’t load private rides. Retry'));
      await tester.pumpAndSettle();
      expect(card('transport', 'arrived-now'), findsOneWidget);
      expect(find.text('Couldn’t load private rides. Retry'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
