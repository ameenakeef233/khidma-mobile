import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:fyptest/models/transport_booking.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/pending_payment_service.dart';
import 'package:fyptest/widgets/attention_badge.dart';
import 'package:fyptest/widgets/active_trip_card.dart';
import 'package:fyptest/widgets/driver_active_job_card.dart';
import 'package:fyptest/widgets/trip_ui.dart';

import 'carpool_service_test.dart' show clientFor;

TransportBooking booking(String status, [String phase = 'assigned']) =>
    TransportBooking.fromMap({
      'id': 'trip',
      'rider_id': 'passenger',
      'pickup_name': 'Campus',
      'destination_name': 'Station',
      'fare': 8,
      'status': status,
      'pickup_phase': phase,
      'scheduled_at': '2026-12-14T12:00:00Z',
    });

void main() {
  test(
    'driver action follows persisted pickup phase and drop off completes trip',
    () {
      expect(booking('accepted').nextActionLabel, 'Head to pickup');
      expect(
        booking('accepted', 'heading_to_pickup').nextActionLabel,
        'Confirm pickup',
      );
      expect(
        booking('accepted', 'picked_up').nextActionLabel,
        'Head to destination',
      );
      expect(booking('in_progress', 'picked_up').nextActionLabel, 'Drop off');
      expect(booking('accepted', 'heading_to_pickup').canCancel, isTrue);
      expect(booking('accepted', 'picked_up').canCancel, isFalse);
      expect(booking('in_progress', 'picked_up').canCancel, isFalse);
    },
  );

  test(
    'payment warning survives completion and excludes paid or cancelled items',
    () {
      expect(hasPendingPayment('completed', 'unpaid'), isTrue);
      expect(hasPendingPayment('completed', 'pending'), isTrue);
      expect(hasPendingPayment('completed', 'paid'), isFalse);
      expect(hasPendingPayment('completed', 'refunded'), isFalse);
      expect(hasPendingPayment('cancelled', 'unpaid'), isFalse);
      expect(hasPendingPayment('finding_driver', 'unpaid'), isFalse);
    },
  );

  testWidgets('both active cards contain route, fare and one detail action', (
    tester,
  ) async {
    for (final card in [
      PassengerTripCard(booking: booking('accepted')),
      DriverTripJobCard(booking: booking('accepted')),
    ]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: card)));
      expect(find.text('Campus'), findsOneWidget);
      expect(find.text('Station'), findsOneWidget);
      expect(find.text('RM 8.00'), findsOneWidget);
      expect(find.text('View details'), findsOneWidget);
      expect(find.byType(TripStepper), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.text('unpaid'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('pending badge updates to settled without leaving the page', (
    tester,
  ) async {
    final source = StreamController<PendingPayments>.broadcast();
    addTearDown(source.close);
    await tester.pumpWidget(
      MaterialApp(
        home: PendingPaymentsBuilder(
          stream: source.stream,
          builder: (_, pending) => AttentionBadge(
            count: pending.total,
            child: const Text('My Activity'),
          ),
        ),
      ),
    );
    source.add(const PendingPayments(rides: 1, delivery: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
    expect(find.text('3'), findsOneWidget);
    source.add(const PendingPayments());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  test('pending totals use current owner and discard cancelled parent carpool rides', () async {
    final calls = <http.Request>[];
    final client = await clientFor((request) async {
      calls.add(request);
      final table = request.url.path.split('/').last;
      final rows = switch (table) {
        'transport_bookings' => [
          {'status': 'completed', 'payment_status': 'unpaid'},
          {'status': 'completed', 'payment_status': 'paid'},
        ],
        'carpool_bookings' => [
          {
            'status': 'accepted',
            'payment_status': 'unpaid',
            'carpool_rides': {'status': 'cancelled'},
          },
          {
            'status': 'completed',
            'payment_status': 'unpaid',
            'carpool_rides': {'status': 'completed'},
          },
        ],
        'delivery_requests' => [
          {'status': 'completed', 'payment_status': 'unpaid'},
        ],
        _ => [
          {'status': 'cancelled', 'payment_status': 'unpaid'},
        ],
      };
      return http.Response(
        jsonEncode(rows),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    final invalidations = StreamController<void>.broadcast();
    addTearDown(invalidations.close);
    final result = await PendingPaymentService(
      client: client,
      updates: CampusService(
        client: client,
        invalidations: invalidations.stream,
      ),
    ).watch().first;
    expect(result.total, 3);
    expect(result.carpool, 1);
    expect(result.market, 0);
    for (final request in calls) {
      final ownerKey = request.url.path.endsWith('marketplace_orders')
          ? 'buyer_id'
          : 'rider_id';
      expect(request.url.queryParameters[ownerKey], 'eq.qa-rider');
    }
  });
}
