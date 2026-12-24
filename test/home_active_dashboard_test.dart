import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/carpool_booking.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/models/transport_booking.dart';
import 'package:fyptest/widgets/active_service_cards.dart';
import 'package:fyptest/widgets/driver_delivery_carpool_cards.dart';
import 'package:fyptest/widgets/home_active_dashboard.dart';
import 'package:fyptest/widgets/trip_ui.dart';

final now = DateTime.utc(2026, 12, 1, 12);

TransportBooking solo(String id, String rider, String? driver, String status) =>
    TransportBooking(
      id: id,
      riderId: rider,
      driverId: driver,
      pickupName: 'Campus',
      pickupLat: 0,
      pickupLng: 0,
      destinationName: 'Residence',
      distanceKm: 2,
      fare: 5,
      status: status,
      paymentStatus: 'unpaid',
      scheduledAt: now,
    );

DeliveryRequest delivery(
  String id,
  String rider,
  String? driver,
  String status,
  String category,
) => DeliveryRequest(
  id: id,
  riderId: rider,
  driverId: driver,
  pickupName: 'Shop',
  pickupLat: 0,
  pickupLng: 0,
  destinationName: 'Campus',
  category: category,
  instructions: '',
  distanceKm: 2,
  fare: 5,
  status: status,
  paymentStatus: 'unpaid',
  createdAt: now,
);

CarpoolRide ride(
  String id,
  String driver,
  String status, {
  DateTime? departure,
}) => CarpoolRide(
  id: id,
  driverId: driver,
  pickupName: 'Campus',
  pickupLat: 0,
  pickupLng: 0,
  destinationName: 'Residence',
  departureAt: departure ?? now.add(const Duration(hours: 2)),
  totalSeats: 3,
  seatsRemaining: 0,
  pricePerSeat: 4,
  status: status,
  createdAt: now,
);

void main() {
  test('customer and driver ownership filters retain every active record', () {
    final solos = [
      solo('a', 'u', 'd', 'finding_driver'),
      solo('b', 'u', 'd', 'accepted'),
      solo('c', 'u', 'd', 'in_progress'),
      solo('d', 'u', 'd', 'completed'),
      solo('e', 'other', 'd', 'accepted'),
    ];
    expect(activeCustomerSolo(solos, 'u').map((r) => r.id), ['a', 'b', 'c']);
    expect(activeDriverSolo(solos, 'd').map((r) => r.id), ['b', 'c', 'e']);
    expect(activeDriverSolo(solos, 'u'), isEmpty);

    final deliveries = [
      delivery('parcel', 'u', 'd', 'accepted', 'parcel'),
      delivery('food', 'u', 'd', 'purchased', 'food'),
      delivery('essentials', 'u', 'd', 'awaiting_approval', 'essentials'),
      delivery('market', 'u', 'd', 'in_progress', 'parcel'),
      delivery('other', 'u', null, 'finding_driver', 'others'),
      delivery('done', 'u', 'd', 'completed', 'food'),
      delivery('someone-else', 'other', 'd', 'accepted', 'parcel'),
    ];
    expect(activeCustomerDeliveries(deliveries, 'u').map((r) => r.id), [
      'parcel',
      'food',
      'essentials',
      'market',
      'other',
    ]);
    expect(activeDriverDeliveries(deliveries, 'd').map((r) => r.id), [
      'parcel',
      'food',
      'essentials',
      'market',
      'someone-else',
    ]);
    expect(activeDriverDeliveries(deliveries, 'u'), isEmpty);

    final rides = [
      ride('full', 'd', 'full'),
      ride(
        'ongoing',
        'd',
        'in_progress',
        departure: now.subtract(const Duration(hours: 1)),
      ),
      ride(
        'past',
        'd',
        'open',
        departure: now.subtract(const Duration(hours: 1)),
      ),
      ride('done', 'd', 'completed'),
      ride('foreign', 'other', 'open'),
    ];
    expect(activeDriverCarpool(rides, 'd', now).map((r) => r.id), [
      'full',
      'ongoing',
      'past',
    ]);
  });

  test('a driver account keeps its customer bookings separate from jobs', () {
    final solos = [
      solo('my-booking', 'driver', null, 'finding_driver'),
      solo('my-job', 'customer', 'driver', 'accepted'),
    ];
    final deliveries = [
      delivery('my-delivery', 'driver', null, 'finding_driver', 'parcel'),
      delivery('my-run', 'customer', 'driver', 'in_progress', 'food'),
    ];
    expect(activeCustomerSolo(solos, 'driver').map((r) => r.id), [
      'my-booking',
    ]);
    expect(activeDriverSolo(solos, 'driver').map((r) => r.id), ['my-job']);
    expect(activeCustomerDeliveries(deliveries, 'driver').map((r) => r.id), [
      'my-delivery',
    ]);
    expect(activeDriverDeliveries(deliveries, 'driver').map((r) => r.id), [
      'my-run',
    ]);
  });

  test('carpool booking remains active after departure until completion', () {
    final booking = CarpoolBooking(
      id: 'b',
      rideId: 'r',
      riderId: 'u',
      seatsRequested: 1,
      status: 'accepted',
      paymentStatus: 'unpaid',
      createdAt: now,
    );
    expect(activeCustomerCarpool([booking], 'u'), hasLength(1));
    expect(
      isActiveCarpoolBooking(booking, ride('r', 'd', 'full'), now: now),
      isTrue,
    );
    expect(
      isActiveCarpoolBooking(
        booking,
        ride(
          'r',
          'd',
          'open',
          departure: now.subtract(const Duration(minutes: 1)),
        ),
        now: now,
      ),
      isTrue,
    );
    expect(
      isActiveCarpoolBooking(
        booking,
        ride(
          'r',
          'd',
          'in_progress',
          departure: now.subtract(const Duration(hours: 1)),
        ),
        now: now,
      ),
      isTrue,
    );
  });

  testWidgets('shared progress layout fits long labels on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(280, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: TripStepper(
              status: 'full',
              labels: [
                'Requested',
                'Awaiting approval',
                'Delivering',
                'Completed',
              ],
            ),
          ),
        ),
      ),
    );
    expect(tripStepIndex('full'), 1);
    expect(tester.takeException(), isNull);
  });

  test('delivery Home actions cannot bypass purchase and approval steps', () {
    expect(
      deliveryHomeAction(delivery('p', 'u', 'd', 'accepted', 'parcel')),
      DeliveryHomeAction.start,
    );
    expect(
      deliveryHomeAction(delivery('o', 'u', 'd', 'accepted', 'others')),
      DeliveryHomeAction.start,
    );
    for (final category in ['food', 'essentials']) {
      expect(
        deliveryHomeAction(delivery('x', 'u', 'd', 'accepted', category)),
        DeliveryHomeAction.details,
      );
      expect(
        deliveryHomeAction(
          delivery('x', 'u', 'd', 'awaiting_approval', category),
        ),
        DeliveryHomeAction.details,
      );
      expect(
        deliveryHomeAction(delivery('x', 'u', 'd', 'purchased', category)),
        DeliveryHomeAction.start,
      );
      expect(
        deliveryHomeAction(delivery('x', 'u', 'd', 'in_progress', category)),
        DeliveryHomeAction.complete,
      );
    }
  });

  testWidgets('driver Home hides both sections when both streams are empty', (
    tester,
  ) async {
    final sources = HomeDashboardStreams(
      customerSolo: Stream.value([]),
      customerDelivery: Stream.value([]),
      customerCarpool: Stream.value([]),
      driverSolo: Stream.value([]),
      driverDelivery: Stream.value([]),
      driverCarpool: Stream.value([]),
      ride: (_) => Stream.value(null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeActiveDashboard(
            userId: 'driver',
            isDriver: true,
            streams: sources,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your Active Bookings'), findsNothing);
    expect(find.text('Your Active Jobs'), findsNothing);
    expect(find.text('No active bookings.'), findsNothing);
    expect(find.text('No active jobs.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'customer Home shows multiple live bookings and removes terminal records',
    (tester) async {
      final soloSource = StreamController<List<TransportBooking>>.broadcast();
      final deliverySource =
          StreamController<List<DeliveryRequest>>.broadcast();
      final carpoolSource = StreamController<List<CarpoolBooking>>.broadcast();
      addTearDown(soloSource.close);
      addTearDown(deliverySource.close);
      addTearDown(carpoolSource.close);
      final activeChanges = <bool>[];
      final sources = HomeDashboardStreams(
        customerSolo: soloSource.stream,
        customerDelivery: deliverySource.stream,
        customerCarpool: carpoolSource.stream,
        driverSolo: Stream.value([]),
        driverDelivery: Stream.value([]),
        driverCarpool: Stream.value([]),
        ride: (_) => Stream.value(null),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeActiveDashboard(
                userId: 'u',
                isDriver: false,
                streams: sources,
                onActiveTransportChanged: activeChanges.add,
              ),
            ),
          ),
        ),
      );
      soloSource.add([
        solo('one', 'u', null, 'finding_driver'),
        solo('two', 'u', null, 'finding_driver'),
      ]);
      deliverySource.add([
        delivery('parcel', 'u', null, 'finding_driver', 'parcel'),
      ]);
      carpoolSource.add([]);
      await tester.pumpAndSettle();
      expect(find.byType(TripCardShell), findsNWidgets(3));
      expect(activeChanges.last, isTrue);
      expect(find.text('Your Active Jobs'), findsNothing);
      soloSource.add([
        solo('one', 'u', null, 'completed'),
        solo('two', 'u', null, 'cancelled'),
      ]);
      deliverySource.add([
        delivery('parcel', 'u', null, 'completed', 'parcel'),
      ]);
      await tester.pumpAndSettle();
      expect(find.byType(TripCardShell), findsNothing);
      expect(activeChanges.last, isFalse);
      expect(find.text('Your Active Bookings'), findsNothing);
      expect(find.text('No active bookings.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'carpool parent loading is visible, terminal ride leaves no section',
    (tester) async {
      final rideSource = StreamController<CarpoolRide?>.broadcast();
      addTearDown(rideSource.close);
      final booking = CarpoolBooking(
        id: 'booking',
        rideId: 'ride',
        riderId: 'u',
        seatsRequested: 1,
        status: 'accepted',
        paymentStatus: 'unpaid',
        createdAt: now,
      );
      final sources = HomeDashboardStreams(
        customerSolo: Stream.value([]),
        customerDelivery: Stream.value([]),
        customerCarpool: Stream.value([booking]),
        driverSolo: Stream.value([]),
        driverDelivery: Stream.value([]),
        driverCarpool: Stream.value([]),
        ride: (_) => rideSource.stream,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeActiveDashboard(
              userId: 'u',
              isDriver: false,
              streams: sources,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      rideSource.add(ride('ride', 'd', 'cancelled'));
      await tester.pumpAndSettle();
      expect(find.text('Your Active Bookings'), findsNothing);
      expect(find.byType(TripCardShell), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
