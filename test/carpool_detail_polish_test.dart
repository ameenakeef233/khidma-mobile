import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/carpool_booking.dart';
import 'package:fyptest/pages/carpool_ride_detail_page.dart';
import 'package:fyptest/pages/campus_private_share_page.dart';
import 'package:fyptest/pages/public_profile_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/widgets/activity_details.dart';
import 'package:fyptest/widgets/campus_sharing.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'carpool_lifecycle_test.dart' show FixtureService;
import 'profile_marketplace_polish_test.dart'
    show initializePolishBackend, polishWidgets;

CarpoolRide sampleRide({String status = 'open', String driver = 'driver'}) =>
    CarpoolRide(
      id: 'ride',
      driverId: driver,
      pickupName: 'UiTM Jasin · Main gate',
      pickupLat: 2.223,
      pickupLng: 102.453,
      destinationName: 'Merlimau Bus Station',
      destinationLat: 2.143,
      destinationLng: 102.429,
      departureAt: DateTime.now().add(const Duration(days: 2)),
      totalSeats: 3,
      seatsRemaining: 1,
      pricePerSeat: 6.32,
      notes: 'Meet near the main entrance, level 1.',
      status: status,
      createdAt: DateTime.now(),
    );
CarpoolBooking sampleBooking({int seats = 1, String payment = 'unpaid'}) =>
    CarpoolBooking(
      id: 'booking',
      rideId: 'ride',
      riderId: 'qa-rider',
      seatsRequested: seats,
      status: 'completed',
      paymentStatus: payment,
      createdAt: DateTime.now(),
    );

class DetailFixture extends FixtureService {
  DetailFixture(super.current, {super.passenger});
  final requests = <(String, int)>[];
  @override
  Future<void> requestBooking({
    required String rideId,
    required int seats,
  }) async => requests.add((rideId, seats));
}

void main() {
  setUpAll(initializePolishBackend);
  tearDownAll(() => Supabase.instance.dispose());
  Future<void> setMode(String mode) async {
    final session = jsonDecode(
      jsonEncode(Supabase.instance.client.auth.currentSession!.toJson()),
    ) as Map<String, dynamic>;
    session['user']['user_metadata']['khidma_mode'] = mode;
    await Supabase.instance.client.auth.recoverSession(jsonEncode(session));
  }

  setUp(() => setMode('normal'));
  Future<void> mount(
    WidgetTester tester,
    DetailFixture service, {
    bool large = false,
  }) async {
    tester.view.physicalSize = Size(large ? 320 : 390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
      await service.bookingChanges.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: large ? KhidmaTheme.dark() : KhidmaTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
          child: child!,
        ),
        home: CarpoolRideDetailPage(rideId: 'ride', carpoolService: service),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  polishWidgets(
    'driver identity sits above the retained map and opens the right profile',
    (tester) async {
      final service = DetailFixture(sampleRide());
      await mount(tester, service);
      final identity = find.byKey(const ValueKey('carpool-driver'));
      expect(
        tester.getBottomLeft(identity).dy,
        lessThan(tester.getTopLeft(find.byType(GoogleMap)).dy),
      );
      expect(
        tester.widget<GoogleMap>(find.byType(GoogleMap)).markers,
        hasLength(2),
      );
      expect(find.byType(ActivityPaymentCard), findsNothing);
      expect(find.text('People'), findsNothing);
      expect(find.text('Details'), findsNothing);
      expect(find.text('Actions'), findsNothing);
      final avatar = find.descendant(
        of: identity,
        matching: find.byType(CircleAvatar),
      );
      expect(tester.getSize(avatar).width, 44);
      await tester.tap(avatar);
      await tester.pumpAndSettle();
      expect(
        tester.widget<PublicProfilePage>(find.byType(PublicProfilePage)).userId,
        'driver',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(CarpoolRideDetailPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  polishWidgets(
    'simplified details keep the price, seat count, notes and join action',
    (tester) async {
      final service = DetailFixture(sampleRide());
      await mount(tester, service);
      await reveal(tester, find.byKey(const ValueKey('carpool-fare')));
      expect(find.text('RM 6.32'), findsOneWidget);
      expect(find.text('Price per seat'), findsOneWidget);
      expect(find.text('1 seat available'), findsOneWidget);
      expect(find.text('2 / 3 booked'), findsOneWidget);
      expect(
        find.text('Meet near the main entrance, level 1.'),
        findsOneWidget,
      );
      await reveal(tester, find.text('Join 1 seat'));
      await tester.tap(find.text('Join 1 seat'));
      await tester.pumpAndSettle();
      expect(service.requests, [('ride', 1)]);
      expect(tester.takeException(), isNull);
    },
  );

  polishWidgets(
    'booked seats retain their total, payment and driver chat controls',
    (tester) async {
      final service = DetailFixture(
        sampleRide(status: 'completed'),
        passenger: sampleBooking(seats: 2),
      );
      await mount(tester, service);
      await reveal(tester, find.byKey(const ValueKey('carpool-fare')));
      expect(find.text('RM 12.64'), findsOneWidget);
      expect(find.text('2 seats · Total'), findsOneWidget);
      expect(find.text('Not paid'), findsOneWidget);
      await reveal(tester, find.text('Pay now'));
      expect(find.text('Chat with driver'), findsOneWidget);
      expect(find.text('Join 1 seat'), findsNothing);
      expect(find.text('Leave carpool'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final driver in [false, true]) {
    polishWidgets(
      'flat carpool details fit enlarged text in ${driver ? 'Job' : 'Normal'} mode',
      (tester) async {
        if (driver) await setMode('driver');
        final service = DetailFixture(
          sampleRide(driver: driver ? 'qa-rider' : 'driver'),
        );
        await mount(tester, service, large: true);
        for (var i = 0; i < 7; i++) {
          await tester.drag(find.byType(ListView).first, const Offset(0, -350));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        expect(find.text(driver ? 'Edit ride' : 'Join 1 seat'), findsOneWidget);
      },
    );
  }

  if (CampusService.enabled) {
    polishWidgets(
      'one toolbar share offers both the ride and private booking status',
      (tester) async {
        final service = DetailFixture(
          sampleRide(status: 'completed'),
          passenger: sampleBooking(),
        );
        await mount(tester, service);
        expect(
          tester.widget<AppBar>(find.byType(AppBar)).actions,
          hasLength(1),
        );
        expect(find.byType(CampusPublishButton), findsNothing);
        expect(find.byType(CampusPrivateShareButton), findsNothing);
        await tester.tap(find.byTooltip('Share ride'));
        await tester.pumpAndSettle();
        expect(find.text('Share booking status'), findsOneWidget);
        expect(find.text('Live Radar visibility'), findsNothing);
        await tester.tap(find.text('Share booking status'));
        await tester.pumpAndSettle();
        final page = tester.widget<CampusPrivateSharePage>(
          find.byType(CampusPrivateSharePage),
        );
        expect(page.id, 'booking');
        expect(page.kind, 'carpool');
        expect(tester.takeException(), isNull);
      },
    );

    polishWidgets(
      'driver can manage Radar visibility through the single share entry point',
      (tester) async {
        await setMode('driver');
        final service = DetailFixture(sampleRide(driver: 'qa-rider'));
        await mount(tester, service);
        expect(
          tester.widget<AppBar>(find.byType(AppBar)).actions,
          hasLength(1),
        );
        await tester.tap(find.byTooltip('Share ride'));
        await tester.pumpAndSettle();
        expect(find.text('Share ride'), findsOneWidget);
        expect(find.text('Live Radar visibility'), findsOneWidget);
        expect(find.text('Share booking status'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
