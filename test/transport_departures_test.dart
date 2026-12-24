import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/services/carpool_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/transport_departures.dart';

class BoardService implements CarpoolService {
  BoardService(this.rows);
  List<CarpoolRide> rows;
  final changes = StreamController<List<CarpoolRide>>.broadcast();
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  String get currentUserId => 'me';
  @override
  Stream<List<CarpoolRide>> watchAvailableRides() async* {
    yield rows;
    yield* changes.stream;
  }
}

CarpoolRide ride(
  String id,
  DateTime departure, {
  int seats = 2,
  String driver = 'driver',
  String status = 'open',
  double price = 3,
}) => CarpoolRide(
  id: id,
  driverId: driver,
  pickupName: 'Campus gate',
  pickupLat: 2.22,
  pickupLng: 102.45,
  destinationName: id,
  destinationLat: 2.23,
  destinationLng: 102.46,
  departureAt: departure,
  totalSeats: 3,
  seatsRemaining: seats,
  pricePerSeat: price,
  status: status,
  createdAt: DateTime(2026, 12, 25),
);

void main() {
  Future<void> mount(
    WidgetTester tester,
    BoardService service,
    DateTime Function() now, {
    bool large = false,
    ValueChanged<CarpoolRide>? onRide,
    VoidCallback? onBrowse,
  }) async {
    tester.view.physicalSize = Size(large ? 320 : 390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: large ? KhidmaTheme.dark() : KhidmaTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: TransportDepartures(
              service: service,
              now: now,
              onRide: onRide ?? (_) {},
              onBrowse: onBrowse ?? () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'calendar filters include all of tomorrow, preserve the chosen day and open the actual ride',
    (tester) async {
      final clock = DateTime(2026, 12, 25, 23, 30);
      final late = ride('Late tomorrow', DateTime(2026, 12, 26, 23, 45));
      final service = BoardService([
        late,
        ride('Tonight', DateTime(2026, 12, 25, 23, 50)),
        ride('Tomorrow morning', DateTime(2026, 12, 26, 8)),
        ride('Another day', DateTime(2026, 12, 27, 8)),
        ride('Full', clock.add(const Duration(minutes: 20)), seats: 0),
        ride('Own ride', clock.add(const Duration(minutes: 20)), driver: 'me'),
        ride('Too close', clock.add(const Duration(minutes: 5))),
        ride(
          'Invalid price',
          clock.add(const Duration(minutes: 20)),
          price: double.nan,
        ),
      ]);
      CarpoolRide? opened;
      await mount(
        tester,
        service,
        () => clock,
        onRide: (value) => opened = value,
      );
      expect(find.text('Today · 1'), findsOneWidget);
      expect(find.text('Tomorrow · 2'), findsOneWidget);
      expect(find.text('Tonight'), findsOneWidget);
      expect(find.text('In 20 min'), findsOneWidget);
      for (final hidden in [
        'Full',
        'Own ride',
        'Too close',
        'Invalid price',
        'Another day',
      ]) {
        expect(find.text(hidden), findsNothing);
      }
      await tester.tap(find.byKey(const ValueKey('carpool-day-1')));
      await tester.pumpAndSettle();
      expect(find.text('Tonight'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Tomorrow morning')).dy,
        lessThan(tester.getTopLeft(find.text('Late tomorrow')).dy),
      );
      await tester.ensureVisible(find.text('Late tomorrow'));
      await tester.tap(find.text('Late tomorrow'));
      expect(opened, same(late));
      service.changes.add([late]);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const ValueKey('carpool-day-1')))
            .selected,
        isTrue,
      );
    },
  );

  testWidgets(
    'starts on tomorrow if today has no seats, and live full rides disappear',
    (tester) async {
      final clock = DateTime(2026, 12, 25, 10);
      final departure = DateTime(2026, 12, 26, 9);
      final service = BoardService([ride('Library', departure)]);
      await mount(tester, service, () => clock);
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const ValueKey('carpool-day-1')))
            .selected,
        isTrue,
      );
      expect(find.text('Library'), findsOneWidget);
      service.changes.add([ride('Library', departure, seats: 0)]);
      await tester.pumpAndSettle();
      expect(find.text('Library'), findsNothing);
      expect(find.text('No upcoming carpools'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
    },
  );

  testWidgets(
    'minute refresh removes a ride once its booking cutoff is reached',
    (tester) async {
      var clock = DateTime(2026, 12, 25, 10);
      final service = BoardService([
        ride('Station', clock.add(const Duration(minutes: 6))),
      ]);
      await mount(tester, service, () => clock);
      expect(find.text('Station'), findsOneWidget);
      clock = clock.add(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text('Station'), findsNothing);
      expect(find.text('No upcoming carpools'), findsOneWidget);
    },
  );

  for (final large in [false, true]) {
    testWidgets(
      'cards stay readable with long locations and text scaling: large=$large',
      (tester) async {
        final clock = DateTime(2026, 12, 25, 10);
        final service = BoardService([
          for (var n = 0; n < 4; n++)
            ride(
              'Campus bus station, north entrance $n',
              clock.add(Duration(hours: n + 1)),
            ),
        ]);
        var browsed = 0;
        await mount(
          tester,
          service,
          () => clock,
          large: large,
          onBrowse: () => browsed++,
        );
        expect(find.text('Campus bus station, north entrance 3'), findsNothing);
        expect(find.text('From Campus gate'), findsNWidgets(3));
        expect(
          tester.getSize(find.text('Carpool board')).height,
          lessThan(120),
        );
        await tester.ensureVisible(find.text('See all 4 rides'));
        await tester.tap(find.text('See all 4 rides'));
        expect(browsed, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
