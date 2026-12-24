import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/earning_entry.dart';
import 'package:fyptest/models/selected_location.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/earnings_service.dart';
import 'package:fyptest/widgets/dashboard_earnings_snapshot.dart';
import 'package:fyptest/widgets/transport_popular_places.dart';
import 'package:fyptest/widgets/transport_fare_estimate.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/services/fare_service.dart';

class EarningsSnapshotFixture implements EarningsService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  Stream<EarningsDashboard> watchDashboard({String? source}) => Stream.value(
    EarningsDashboard.fromMap({
      'summary': {'total_earned': 245.75, 'available': 80.5},
      'entries': [],
    }),
  );
}

class PopularPlacesFixture implements CampusService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  Stream<T> watch<T>(Future<T> Function() query) => Stream.fromFuture(query());
  @override
  Future<List<Map<String, dynamic>>> radar(
    double south,
    double west,
    double north,
    double east,
  ) async => [
    {
      'kind': 'solo',
      'title': 'Bus station',
      'lat': 2.23,
      'lng': 102.45,
      'details': {'completed_requests': 12},
    },
    {
      'kind': 'solo',
      'title': 'Shopping centre',
      'lat': 2.3,
      'lng': 102.5,
      'details': {'completed_requests': 7},
    },
    {
      'kind': 'listing',
      'title': 'A book',
      'lat': 2.2,
      'lng': 102.4,
      'details': {'completed_requests': 99},
    },
  ];
}

void main() {
  for (final large in [false, true]) {
    testWidgets(
      'Transport tools and Dashboard amounts are usable at large text=$large',
      (tester) async {
        tester.view.physicalSize = const Size(320, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SelectedLocation? selected;
        var earningsOpened = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: large ? KhidmaTheme.dark() : KhidmaTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
              child: child!,
            ),
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  DashboardEarningsSnapshot(
                    service: EarningsSnapshotFixture(),
                    onOpen: () => earningsOpened = true,
                  ),
                  const SizedBox(height: 24),
                  const TransportFareEstimate(),
                  TransportPopularPlaces(
                    service: PopularPlacesFixture(),
                    onSelect: (place) => selected = place,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('RM 245.75'), findsOneWidget);
        expect(find.text('RM 80.50'), findsOneWidget);
        await tester.ensureVisible(find.text('View earnings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View earnings'));
        expect(earningsOpened, isTrue);
        await tester.scrollUntilVisible(find.byType(Slider), 250);
        await tester.pumpAndSettle();
        expect(
          find.text('RM ${FareService.estimate(3).toStringAsFixed(2)}'),
          findsOneWidget,
        );
        await tester.drag(find.byType(Slider), const Offset(80, 0));
        await tester.pumpAndSettle();
        expect(
          tester.widget<Slider>(find.byType(Slider)).value,
          greaterThan(3),
        );
        await tester.scrollUntilVisible(
          find.text('Bus station').hitTestable(),
          250,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bus station'));
        expect(selected?.latitude, 2.23);
        expect(selected?.name, 'Bus station');
        expect(find.text('A book'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
