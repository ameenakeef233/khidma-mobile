import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/carpool_booking.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/widgets/active_service_cards.dart';
import 'package:fyptest/widgets/adaptive_amount_row.dart';
import 'package:fyptest/widgets/meetup_payment_notice.dart';

DeliveryRequest delivery(String status, {String? runner}) => DeliveryRequest(
  id: 'qa-delivery',
  riderId: 'qa-rider',
  driverId: runner,
  pickupName: 'Campus entrance',
  pickupLat: 0,
  pickupLng: 0,
  destinationName: 'Residence block',
  category: 'parcel',
  instructions: '',
  distanceKm: 3,
  fare: 8.5,
  status: status,
  paymentStatus: 'unpaid',
  createdAt: DateTime.utc(2026, 12, 1),
);

void main() {
  testWidgets(
    'active delivery summary follows backend lifecycle and disappears',
    (tester) async {
      final source = StreamController<List<DeliveryRequest>>();
      addTearDown(source.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ActiveDeliverySection(requests: source.stream)),
        ),
      );
      source.add([delivery('finding_driver')]);
      await tester.pumpAndSettle();
      expect(find.text('Finding a runner...'), findsOneWidget);
      source.add([delivery('accepted')]);
      await tester.pumpAndSettle();
      expect(find.text('Runner assigned'), findsOneWidget);
      source.add([delivery('in_progress')]);
      await tester.pumpAndSettle();
      expect(find.text('Delivery in progress'), findsOneWidget);
      source.add([delivery('completed')]);
      await tester.pumpAndSettle();
      expect(find.text('Active delivery'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test('accepted carpool remains active when full or ongoing, ends on terminal ride', () {
    final booking = CarpoolBooking(
      id: 'b',
      rideId: 'r',
      riderId: 'u',
      seatsRequested: 1,
      status: 'accepted',
      paymentStatus: 'unpaid',
      createdAt: DateTime.utc(2026, 12, 1),
    );
    CarpoolRide ride(String status) => CarpoolRide(
      id: 'r',
      driverId: 'd',
      pickupName: 'A',
      pickupLat: 0,
      pickupLng: 0,
      destinationName: 'B',
      departureAt: DateTime.utc(2026, 12, 2),
      totalSeats: 1,
      seatsRemaining: 0,
      pricePerSeat: 100,
      status: status,
      createdAt: DateTime.utc(2026, 12, 1),
    );
    for (final status in ['full', 'in_progress']) {
      expect(isActiveCarpoolBooking(booking, ride(status),
        now: DateTime.utc(2026, 12, 1)), isTrue);
    }
    for (final status in ['completed', 'cancelled', 'expired']) {
      expect(isActiveCarpoolBooking(booking, ride(status),
        now: DateTime.utc(2026, 12, 1)), isFalse);
    }
  });

  testWidgets(
    'amount rows keep full currency on narrow widths and text scaling',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(240, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 190,
                  child: AdaptiveAmountRow(
                    label: 'Estimated maximum including shopping assistance',
                    amount: 'RM 123,456,789.99',
                    amountStyle: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 20,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('RM 123,456,789.99'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('pricing labels and amounts share two aligned columns', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SizedBox(
        width: 320,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AdaptiveAmountRow(label: 'Delivery fee', amount: 'RM 8.50'),
          AdaptiveAmountRow(
            label: 'Estimated total including shopping assistance',
            amount: 'RM 123,456.78',
          ),
        ]),
      )),
    ));
    expect(tester.getTopLeft(find.text('Delivery fee')).dx,
        tester.getTopLeft(find.text('Estimated total including shopping assistance')).dx);
    expect(tester.getTopRight(find.text('RM 8.50')).dx,
        tester.getTopRight(find.text('RM 123,456.78')).dx);
    expect(tester.takeException(), isNull);
  });

  testWidgets('meetup notice states the direct payment rule', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: MeetupPaymentNotice())),
    );
    expect(find.text('Pay directly to the seller'), findsOneWidget);
    expect(
      find.textContaining('Online payment is not available'),
      findsOneWidget,
    );
  });
}
