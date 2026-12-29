import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/models/transport_booking.dart';
import 'package:fyptest/navigation/main_navigation.dart';
import 'package:fyptest/pages/driver_jobs_page.dart';
import 'package:fyptest/pages/register_driver_page.dart';
import 'package:fyptest/services/app_mode_service.dart';
import 'package:fyptest/services/booking_service.dart';
import 'package:fyptest/services/carpool_service.dart';
import 'package:fyptest/services/delivery_service.dart';
import 'package:fyptest/services/driver_status_service.dart';
import 'package:fyptest/services/driver_vehicle_service.dart';
import 'package:fyptest/widgets/driver_work_panel.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/khidma_design.dart';

import 'app_mode_test.dart' show reply;
import 'carpool_service_test.dart' show clientFor, driverClientFor;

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
  String? acceptedVehicle;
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
  Future<void> acceptBooking(String id, {String? vehicleId}) async {
    accepted = id;
    acceptedVehicle = vehicleId;
  }
}

class DeliveryFixture extends DeliveryService {
  DeliveryFixture(SupabaseClient client) : super(client: client);
  String? accepted;
  String? acceptedVehicle;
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
  Future<void> acceptRequest(String id, {String? vehicleId}) async {
    accepted = id;
    acceptedVehicle = vehicleId;
  }
}

class VehicleFixture extends DriverVehicleService {
  VehicleFixture(SupabaseClient client, this.activeId, {this.count = 2})
    : super(client: client);

  final int count;
  String? activeId;
  Completer<void>? nextWrite;

  @override
  Future<List<DriverVehicle>> listVehicles() async => [
    if (count >= 1)
      DriverVehicle(
        id: 'first',
        model: 'Myvi',
        plateNumber: 'ABC 123',
        isActive: activeId == 'first',
        photoPath: 'qa/myvi.jpg',
      ),
    if (count >= 2)
      DriverVehicle(
        id: 'second',
        model: 'City',
        plateNumber: 'XYZ 456',
        isActive: activeId == 'second',
        photoPath: 'qa/city.jpg',
      ),
  ];

  @override
  Future<String> photoUrl(String path) async =>
      throw StateError('The work-navigation fixture has no photo transport.');

  @override
  Future<void> setActive(String id, bool active) async {
    final write = nextWrite;
    nextWrite = null;
    if (write != null) await write.future;
    if (active) {
      activeId = id;
    } else if (activeId == id) {
      activeId = null;
    }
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
    String? activeVehicle = 'first',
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
            vehicleService: VehicleFixture(client, activeVehicle),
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
    final (s, _) = await pumpWork(tester, activeVehicle: 'second');
    final accept = find.descendant(
      of: find.byKey(const ValueKey('all-job-transport:Open solo')),
      matching: find.text('Accept'),
    );
    await tester.ensureVisible(accept);
    await tester.pumpAndSettle();
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(s.accepted, 'Open solo');
    expect(s.acceptedVehicle, 'second');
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
  testWidgets('vehicle switches stay put during saves and recover on failure', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = (await tester.runAsync(
      () => driverClientFor((r) async => reply(r, {'role': 2})),
    ))!;
    addTearDown(client.dispose);
    final vehicles = VehicleFixture(client, 'first');
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: DriverVehiclesPage(service: vehicles),
      ),
    );
    await tester.pumpAndSettle();
    Finder toggle(String id) => find.byKey(ValueKey('vehicle-active-$id'));
    Switch switchFor(String id) => tester.widget<Switch>(toggle(id));
    final firstPosition = tester.getTopLeft(toggle('first'));
    expect(switchFor('first').value, isTrue);
    expect(switchFor('second').value, isFalse);

    final write = Completer<void>();
    vehicles.nextWrite = write;
    await tester.tap(toggle('second'));
    await tester.pump();
    expect(switchFor('first').value, isFalse);
    expect(switchFor('second').value, isTrue);
    expect(switchFor('first').onChanged, isNull);
    expect(find.text('Saving…'), findsOneWidget);
    expect(find.text('ABC 123'), findsOneWidget);
    expect(find.text('XYZ 456'), findsOneWidget);
    expect(vehicles.activeId, 'first');
    write.complete();
    await tester.pumpAndSettle();
    expect(vehicles.activeId, 'second');
    expect(tester.getTopLeft(toggle('first')), firstPosition);

    final failedWrite = Completer<void>();
    vehicles.nextWrite = failedWrite;
    await tester.tap(toggle('first'));
    await tester.pump();
    failedWrite.completeError(StateError('fixture connection error'));
    await tester.pumpAndSettle();
    expect(switchFor('first').value, isFalse);
    expect(switchFor('second').value, isTrue);
    expect(find.textContaining('Could not save'), findsOneWidget);

    await tester.tap(toggle('second'));
    await tester.pumpAndSettle();
    expect(switchFor('second').value, isFalse);
    expect(vehicles.activeId, isNull);
  });

  Future<(VehicleFixture, StatusFixture)> pumpAvailability(
    WidgetTester tester, {
    required int vehicleCount,
    String? activeId,
    bool driverMode = true,
  }) async {
    final client = (await tester.runAsync(
      () => clientFor(
        (request) async => reply(request, {'role': 2}),
        driverMode: driverMode,
      ),
    ))!;
    addTearDown(client.dispose);
    final mode = AppModeService(client: client);
    addTearDown(mode.dispose);
    await tester.runAsync(mode.load);
    final vehicles = VehicleFixture(client, activeId, count: vehicleCount);
    final status = StatusFixture(client);
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.dark(),
        home: Scaffold(
          body: DriverAvailabilityCard(
            service: status,
            modeService: mode,
            vehicleService: vehicles,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (vehicles, status);
  }

  final availabilitySwitch = find.byKey(
    const ValueKey('driver-availability-switch'),
  );

  testWidgets('going online asks each time there are multiple vehicles', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final (vehicles, status) = await pumpAvailability(
      tester,
      vehicleCount: 2,
      activeId: 'first',
    );
    expect(find.text('My vehicles'), findsOneWidget);
    await tester.tap(availabilitySwitch);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Choose a vehicle'), findsOneWidget);
    expect(find.text('ABC 123'), findsOneWidget);
    expect(find.text('XYZ 456'), findsOneWidget);
    await tester.tap(find.text('City'));
    await tester.pump();
    expect(status.online, isFalse);
    expect(vehicles.activeId, 'first');
    final write = Completer<void>();
    vehicles.nextWrite = write;
    await tester.tap(find.text('Go online'));
    await tester.pump();
    expect(status.online, isFalse);
    write.complete();
    await tester.pumpAndSettle();
    expect(vehicles.activeId, 'second');
    expect(status.online, isTrue);
    expect(find.text('Online for job offers'), findsOneWidget);

    await tester.tap(availabilitySwitch);
    await tester.pumpAndSettle();
    expect(status.online, isFalse);
    expect(find.text('Choose a vehicle'), findsNothing);
    await tester.tap(availabilitySwitch);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Choose a vehicle'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(status.online, isFalse);
    expect(vehicles.activeId, 'second');
  });

  testWidgets(
    'one vehicle is activated directly and a failed save leaves the driver offline',
    (tester) async {
      final (vehicles, status) = await pumpAvailability(
        tester,
        vehicleCount: 1,
      );
      final write = Completer<void>();
      vehicles.nextWrite = write;
      await tester.tap(availabilitySwitch);
      await tester.pump();
      write.completeError(StateError('fixture connection error'));
      await tester.pumpAndSettle();
      expect(status.online, isFalse);
      expect(
        find.text('Unable to update availability. Try again.'),
        findsOneWidget,
      );

      await tester.tap(availabilitySwitch);
      await tester.pumpAndSettle();
      expect(vehicles.activeId, 'first');
      expect(status.online, isTrue);
      expect(find.text('Choose a vehicle'), findsNothing);
    },
  );

  testWidgets('vehicle management is hidden in Normal mode', (tester) async {
    await pumpAvailability(tester, vehicleCount: 2, driverMode: false);
    expect(find.text('My vehicles'), findsNothing);
    expect(availabilitySwitch, findsNothing);
  });

  testWidgets('driver stays offline while setting up the first vehicle', (
    tester,
  ) async {
    final (vehicles, status) = await pumpAvailability(tester, vehicleCount: 0);
    await tester.tap(availabilitySwitch);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final dialog = find.byType(AlertDialog);
    expect(find.text('Set up a vehicle'), findsOneWidget);
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('My vehicles')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DriverVehiclesPage), findsOneWidget);
    expect(find.text('Add vehicle'), findsOneWidget);
    expect(vehicles.activeId, isNull);
    expect(status.online, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('You’re offline'), findsOneWidget);
  });

  test(
    'availability is shared by work views for the signed-in driver',
    () async {
      final client = await driverClientFor(
        (request) async => reply(request, []),
      );
      addTearDown(client.dispose);
      final dashboard = DriverStatusService(client: client);
      final jobs = DriverStatusService(client: client);
      final updates = <bool>[];
      jobs.activeStatusChanges.addListener(() {
        final status = jobs.activeStatusChanges.value!;
        expect(status.userId, 'qa-rider');
        updates.add(status.online);
      });
      await dashboard.setActive(true);
      await jobs.setActive(false);
      expect(updates, [true, false]);
    },
  );

  testWidgets('accepting a job with all vehicles off opens activation help', (
    tester,
  ) async {
    final (solo, _) = await pumpWork(tester, activeVehicle: null);
    final accept = find.descendant(
      of: find.byKey(const ValueKey('all-job-transport:Open solo')),
      matching: find.text('Accept'),
    );
    await tester.ensureVisible(accept);
    await tester.pumpAndSettle();
    await tester.tap(accept);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Activate a vehicle'), findsOneWidget);
    expect(solo.accepted, isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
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
      expect(d.acceptedVehicle, 'first');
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
    final active = find.text('Active');
    await Scrollable.ensureVisible(tester.element(active), alignment: 0.3);
    await tester.pumpAndSettle();
    await tester.tap(active.hitTestable());
    await tester.pumpAndSettle();
    expect(
      tester.widget<SegmentedButton<DriverJobStage>>(
        find.byType(SegmentedButton<DriverJobStage>),
      ).selected,
      {DriverJobStage.active},
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
