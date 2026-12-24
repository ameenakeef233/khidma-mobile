import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/models/transport_booking.dart';
import 'package:fyptest/navigation/main_navigation.dart';
import 'package:fyptest/pages/driver_jobs_page.dart';
import 'package:fyptest/services/app_mode_service.dart';
import 'package:fyptest/services/booking_service.dart';
import 'package:fyptest/services/carpool_service.dart';
import 'package:fyptest/services/delivery_service.dart';
import 'package:fyptest/services/driver_status_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/khidma_design.dart';

import 'app_mode_test.dart' show reply;
import 'carpool_service_test.dart' show driverClientFor;

final now = DateTime.now();
TransportBooking solo(
  String name,
  String status, {
  String? driver = 'qa-rider',
  String rider = 'customer',
}) => TransportBooking(
  id: name,
  riderId: rider,
  driverId: driver,
  pickupName: name,
  pickupLat: 2,
  pickupLng: 102,
  destinationName: 'Campus',
  distanceKm: 3,
  fare: 8,
  status: status,
  paymentStatus: 'unpaid',
  scheduledAt: now,
);
DeliveryRequest delivery(
  String name,
  String status, {
  String? driver = 'qa-rider',
  String rider = 'customer',
}) => DeliveryRequest(
  id: name,
  riderId: rider,
  driverId: driver,
  pickupName: name,
  pickupLat: 2,
  pickupLng: 102,
  destinationName: 'Campus',
  category: 'food',
  instructions: 'Lunch',
  distanceKm: 3,
  fare: 8,
  status: status,
  paymentStatus: 'unpaid',
  createdAt: now,
);
CarpoolRide carpool(String name, String status, {bool past = false}) =>
    CarpoolRide(
      id: name,
      driverId: 'qa-rider',
      pickupName: name,
      pickupLat: 2,
      pickupLng: 102,
      destinationName: 'Campus',
      departureAt: past
          ? now.subtract(const Duration(hours: 2))
          : now.add(const Duration(hours: 2)),
      totalSeats: 3,
      seatsRemaining: 2,
      pricePerSeat: 4,
      status: status,
      createdAt: now,
    );

class SoloFixture extends BookingService {
  SoloFixture(SupabaseClient client) : super(client: client);
  String? accepted;
  @override
  Stream<List<TransportBooking>> watchAvailableBookings() => Stream.value(
    accepted == null
        ? [
            solo('Open solo', 'finding_driver', driver: null),
            solo(
              'Own booking',
              'finding_driver',
              driver: null,
              rider: 'qa-rider',
            ),
            solo('Stale offer', 'accepted'),
          ]
        : [],
  );
  @override
  Stream<List<TransportBooking>> watchMyAcceptedJobs() => Stream.value([
    solo('Active solo', 'accepted'),
    solo('Past solo', 'completed'),
    solo('Other driver', 'accepted', driver: 'someone-else'),
    if (accepted != null) solo('Open solo', 'accepted'),
  ]);
  @override
  Future<void> acceptBooking(String id) async {
    accepted = id;
  }
}

class DeliveryFixture extends DeliveryService {
  DeliveryFixture(SupabaseClient client) : super(client: client);
  String? accepted;
  @override
  Stream<List<DeliveryRequest>> watchAvailableRequests() => Stream.value(
    accepted == null
        ? [
            delivery('Open delivery', 'finding_driver', driver: null),
            delivery(
              'Own delivery',
              'finding_driver',
              driver: null,
              rider: 'qa-rider',
            ),
          ]
        : [],
  );
  @override
  Stream<List<DeliveryRequest>> watchMyAcceptedRequests() => Stream.value([
    delivery('Purchased delivery', 'purchased'),
    delivery('Needs approval', 'awaiting_approval'),
    delivery('Past delivery', 'completed'),
    if (accepted != null) delivery('Open delivery', 'accepted'),
  ]);
  @override
  Future<void> acceptRequest(String id) async {
    accepted = id;
  }
}

class CarpoolFixture extends CarpoolService {
  CarpoolFixture(SupabaseClient client) : super(client: client);
  @override
  Stream<List<CarpoolRide>> watchMyRidesAsDriver() => Stream.value([
    carpool('Upcoming carpool', 'open'),
    carpool('Past carpool', 'completed'),
    carpool('Departed slot', 'open', past: true),
  ]);
}

class StatusFixture extends DriverStatusService {
  StatusFixture(SupabaseClient client) : super(client: client);
  bool online = false;
  @override
  Future<bool> getMyActiveStatus() async => online;
  @override
  Future<void> setActive(bool value) async {
    online = value;
  }
}

void main() {
  test(
    'job stage filters preserve purchases, approvals and all terminal states',
    () {
      for (final status in [
        'accepted',
        'purchased',
        'awaiting_approval',
        'in_progress',
      ]) {
        expect(driverJobMatchesStage(status, DriverJobStage.active), true);
        expect(driverJobMatchesStage(status, DriverJobStage.history), false);
      }
      for (final status in ['completed', 'cancelled', 'rejected', 'expired']) {
        expect(driverJobMatchesStage(status, DriverJobStage.history), true);
        expect(driverJobMatchesStage(status, DriverJobStage.available), false);
      }
      expect(
        driverJobMatchesStage('finding_driver', DriverJobStage.available),
        true,
      );
      expect(
        driverJobMatchesStage('pending_payment', DriverJobStage.active),
        false,
      );
      expect(
        driverCarpoolMatchesStage(
          carpool('r', 'open'),
          DriverJobStage.active,
          now,
        ),
        true,
      );
      expect(
        driverCarpoolMatchesStage(
          carpool('r', 'in_progress', past: true),
          DriverJobStage.active,
          now,
        ),
        true,
      );
      expect(
        driverCarpoolMatchesStage(
          carpool('r', 'open', past: true),
          DriverJobStage.history,
          now,
        ),
        false,
      );
    },
  );

  for (final driver in [false, true]) {
    testWidgets(
      '${driver ? 'Driver' : 'Normal'} navigation matches the approved personality layout',
      (tester) async {
        var index = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: KhidmaTheme.light(),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: Text('page-$index'),
                bottomNavigationBar: MainNavigationBar(
                  isDriver: driver,
                  selectedIndex: index,
                  onSelected: (value) => setState(() => index = value),
                ),
              ),
            ),
          ),
        );
        final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(
          bar.destinations.cast<NavigationDestination>().map((d) => d.label),
          driver
              ? ['Dashboard', 'Jobs', 'Earnings', 'Community', 'Profile']
              : ['Home', 'Transport', 'Marketplace', 'Community', 'Profile'],
        );
        expect(bar.backgroundColor, KhidmaColors.card);
        expect(bar.indicatorColor, KhidmaColors.softGreen);
        final tabs = driver
            ? ['Dashboard', 'Jobs', 'Earnings', 'Community', 'Profile']
            : ['Home', 'Transport', 'Marketplace', 'Community', 'Profile'];
        for (final tab in tabs) {
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
          expect(index, tabs.indexOf(tab));
        }
        expect(find.text('Inbox'), findsNothing);
        expect(find.text('Explore'), findsNothing);
      },
    );
  }

  Future<(SoloFixture, DeliveryFixture)> pumpWork(
    WidgetTester tester, {
    double scale = 1,
    bool dark = false,
  }) async {
    final client = (await tester.runAsync(
      () => driverClientFor((r) async => reply(r, {'role': 2})),
    ))!;
    addTearDown(client.dispose);
    final mode = AppModeService(client: client);
    addTearDown(mode.dispose);
    await tester.runAsync(mode.load);
    final s = SoloFixture(client), d = DeliveryFixture(client);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? KhidmaTheme.dark() : KhidmaTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: DriverJobsPage(
            asWorkHome: true,
            modeService: mode,
            bookingService: s,
            deliveryService: d,
            carpoolService: CarpoolFixture(client),
            driverStatusService: StatusFixture(client),
          ),
          bottomNavigationBar: MainNavigationBar(
            isDriver: true,
            selectedIndex: 1,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (s, d);
  }

  testWidgets(
    'Work opens available jobs directly and separates active/history ownership',
    (tester) async {
      await pumpWork(tester);
      expect(find.text('Open solo'), findsOneWidget);
      expect(find.text('Open delivery'), findsOneWidget);
      expect(find.text('Post a carpool ride'), findsOneWidget);
      expect(find.text('Shop in Market'), findsNothing);
      expect(find.text('Own booking'), findsNothing);
      expect(find.text('Stale offer'), findsNothing);
      await tester.tap(find.text('Active'));
      await tester.pumpAndSettle();
      expect(find.text('Active solo'), findsOneWidget);
      expect(find.text('Past solo'), findsNothing);
      expect(find.text('Other driver'), findsNothing);
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(find.text('Past solo'), findsOneWidget);
      expect(find.text('Active solo'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Jobs All remains readable and offers carpool posting in dark mode',
    (tester) async {
      await pumpWork(tester, dark: true);
      await tester.ensureVisible(find.text('Post a carpool ride'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Post a carpool ride'))).brightness,
        Brightness.dark,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('accepting a solo job opens Active without leaving Work', (
    tester,
  ) async {
    final (s, _) = await pumpWork(tester);
    final accept = find.descendant(
      of: find.byKey(const ValueKey('all-job-transport:Open solo')),
      matching: find.text('Accept'),
    );
    await tester.ensureVisible(accept);
    await tester.pumpAndSettle();
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(s.accepted, 'Open solo');
    expect(
      tester
          .widget<SegmentedButton<DriverJobStage>>(
            find.byType(SegmentedButton<DriverJobStage>),
          )
          .selected,
      {DriverJobStage.active},
    );
    expect(find.text('Open solo'), findsOneWidget);
    expect(find.text('Jobs'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'delivery acceptance keeps Delivery selected and includes approval states',
    (tester) async {
      final (_, d) = await pumpWork(tester);
      await tester.tap(find.text('Delivery'));
      await tester.pumpAndSettle();
      expect(find.text('Open delivery'), findsOneWidget);
      expect(find.text('Own delivery'), findsNothing);
      await tester.ensureVisible(find.text('Accept').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accept').first);
      await tester.pumpAndSettle();
      expect(d.accepted, 'Open delivery');
      await tester.scrollUntilVisible(
        find.text('Open delivery'),
        120,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('work-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Open delivery'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Purchased delivery'),
        -120,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('work-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Purchased delivery'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Needs approval'),
        120,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('work-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Needs approval'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('carpool posting and existing rides remain reachable in Work', (
    tester,
  ) async {
    await pumpWork(tester);
    await tester.tap(find.text('Carpool'));
    await tester.pumpAndSettle();
    expect(find.text('Post a carpool ride'), findsOneWidget);
    await tester.tap(find.text('Active'));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming carpool'), findsOneWidget);
    expect(find.text('Past carpool'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Departed slot'),
      120,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('work-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Departed slot'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('History'),
      -120,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('work-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Past carpool'), findsOneWidget);
    expect(find.text('Departed slot'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Work and shared navigation fit narrow screens with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpWork(tester, scale: 2);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Active'),
      120,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('work-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Active'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
