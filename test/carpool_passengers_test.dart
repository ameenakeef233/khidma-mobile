import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/carpool_booking.dart';
import 'package:fyptest/pages/carpool_ride_detail_page.dart';
import 'package:fyptest/pages/carpool_chat_page.dart';
import 'package:fyptest/pages/public_profile_page.dart';
import 'package:fyptest/pages/driver_jobs_page.dart';
import 'package:fyptest/services/app_mode_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/community_identity.dart';

import 'carpool_lifecycle_test.dart' show FixtureService;
import 'carpool_detail_polish_test.dart' show sampleRide;
import 'profile_marketplace_polish_test.dart'
    show initializePolishBackend, polishWidgets;
import 'work_navigation_test.dart'
    show SoloFixture, DeliveryFixture, CarpoolFixture, StatusFixture;

CarpoolBooking passenger(
  String id, {
  String payment = 'unpaid',
  int seats = 1,
  String status = 'accepted',
}) => CarpoolBooking(
  id: id,
  rideId: 'ride',
  riderId: 'person-$id',
  seatsRequested: seats,
  status: status,
  paymentStatus: payment,
  createdAt: DateTime(2026, 12, 23),
);

class PassengerFixture extends FixtureService {
  PassengerFixture() : super(sampleRide(driver: 'qa-rider'));
  List<CarpoolBooking> rows = [
    passenger('one'),
    passenger('two', payment: 'paid', seats: 2),
    passenger('cancelled', status: 'cancelled'),
  ];
  final passengers = StreamController<List<CarpoolBooking>>.broadcast();
  final payments = <String>[];
  @override
  Stream<List<CarpoolBooking>> watchBookingsForRide(String id) async* {
    yield rows;
    yield* passengers.stream;
  }

  @override
  Future<void> markBookingAsPaid(String id) async {
    payments.add(id);
    rows = [
      for (final b in rows)
        b.id == id
            ? passenger(id, payment: 'paid', seats: b.seatsRequested)
            : b,
    ];
    passengers.add(rows);
  }
}

void main() {
  setUpAll(initializePolishBackend);
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() async {
    final session = jsonDecode(
      jsonEncode(Supabase.instance.client.auth.currentSession!.toJson()),
    );
    session['user']['user_metadata']['khidma_mode'] = 'driver';
    await Supabase.instance.client.auth.recoverSession(jsonEncode(session));
  });
  Future<void> mount(
    WidgetTester tester,
    PassengerFixture service, {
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
      await service.passengers.close();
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

  Future<void> reveal(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  polishWidgets(
    'passenger list shows seats and payments and updates when cash is marked paid',
    (tester) async {
      final service = PassengerFixture();
      await mount(tester, service);
      await reveal(tester, find.byKey(const ValueKey('carpool-passengers')));
      expect(find.text('3 seats booked'), findsOneWidget);
      expect(find.byKey(const ValueKey('passenger-cancelled')), findsNothing);
      expect(find.byKey(const ValueKey('passenger-cash-two')), findsNothing);
      await reveal(tester, find.byKey(const ValueKey('passenger-cash-one')));
      await tester.tap(find.byKey(const ValueKey('passenger-cash-one')));
      await tester.pumpAndSettle();
      expect(service.payments, ['one']);
      expect(find.byKey(const ValueKey('passenger-cash-one')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('passenger-payment-one')),
          matching: find.text('Paid'),
        ),
        findsOneWidget,
      );
      service.rows = [];
      service.passengers.add([]);
      await tester.pumpAndSettle();
      expect(find.text('No passengers have joined yet.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  polishWidgets(
    'passenger avatar, name and chat target the correct passenger and booking',
    (tester) async {
      final service = PassengerFixture();
      await mount(tester, service);
      for (final part in ['avatar', 'name']) {
        final target = find.byKey(ValueKey('passenger-$part-one'));
        await reveal(tester, target);
        await tester.tap(
          part == 'name'
              ? find
                    .descendant(of: target, matching: find.byType(InkWell))
                    .first
              : target,
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<PublicProfilePage>(find.byType(PublicProfilePage))
              .userId,
          'person-one',
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      final target = find.byKey(const ValueKey('passenger-chat-two'));
      await reveal(tester, target);
      await tester.tap(target);
      await tester.pumpAndSettle();
      final chat = tester.widget<CarpoolChatPage>(find.byType(CarpoolChatPage));
      expect(chat.bookingId, 'two');
      expect(chat.otherPartyId, 'person-two');
      expect(tester.takeException(), isNull);
    },
  );
  polishWidgets(
    'passenger controls and payment tags fit large text in dark mode',
    (tester) async {
      final service = PassengerFixture();
      await mount(tester, service, large: true);
      await reveal(tester, find.byKey(const ValueKey('passenger-payment-two')));
      expect(find.byType(CommunityAvatar), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
  polishWidgets(
    'carpool History opens the same detail page used by active rides',
    (tester) async {
      final client = Supabase.instance.client;
      final mode = AppModeService(client: client);
      // The fake profile is a normal user; metadata already selects Job mode.
      await tester.pumpWidget(
        MaterialApp(
          home: DriverJobsPage(
            bookingService: SoloFixture(client),
            deliveryService: DeliveryFixture(client),
            carpoolService: CarpoolFixture(client),
            driverStatusService: StatusFixture(client),
            trackLocation: false,
          ),
        ),
      );
      addTearDown(mode.dispose);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Carpool'));
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Past carpool'));
      await tester.tap(find.text('Past carpool'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CarpoolRideDetailPage>(find.byType(CarpoolRideDetailPage))
            .rideId,
        'Past carpool',
      );
      expect(find.text('Carpool slot'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
