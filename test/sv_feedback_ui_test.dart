import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/campus_radar_page.dart';
import 'package:fyptest/pages/delivery_page.dart';
import 'package:fyptest/pages/delivery_request_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/widgets/driver_job_hint.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'profile_marketplace_polish_test.dart' show initializePolishBackend;
import 'radar_delivery_scope_test.dart' show FakeDelivery, FakeRoutes;
import 'support/fake_google_maps.dart';

class RadarFixture implements CampusService {
  bool offline = false;
  final changes = StreamController<void>.broadcast();
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  Future<List<Map<String, dynamic>>> radar(
    double south,
    double west,
    double north,
    double east,
  ) async {
    if (offline) throw StateError('offline');
    return [
      {
        'id': 'listing',
        'kind': 'listing',
        'resource_id': 'item',
        'title': 'Study lamp',
        'lat': 2.225,
        'lng': 102.455,
      },
    ];
  }

  @override
  Stream<T> watch<T>(Future<T> Function() query) async* {
    yield await query();
    yield* changes.stream.asyncMap((_) => query());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initializePolishBackend);
  tearDownAll(() => Supabase.instance.dispose());
  setUp(useFakeGoogleMaps);

  testWidgets('Home radar renders live markers and opens a full map', (
    tester,
  ) async {
    final service = RadarFixture();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        home: Scaffold(
          body: SizedBox(
            height: 300,
            child: CampusRadarPage(embedded: true, service: service),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<GoogleMap>(find.byType(GoogleMap))
          .markers
          .single
          .infoWindow
          .title,
      'Study lamp',
    );
    expect(find.byType(AppBar), findsNothing);
    await tester.tap(find.byTooltip('Open full map'));
    await tester.pumpAndSettle();
    expect(find.text('Campus Live Radar'), findsOneWidget);
    expect(find.byTooltip('Recenter'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Open full map'), findsOneWidget);
  });

  testWidgets('Home radar failure exposes retry and recovers markers', (
    tester,
  ) async {
    final service = RadarFixture()..offline = true;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await service.changes.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 300,
            child: CampusRadarPage(embedded: true, service: service),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unable to load this area. Try again.'), findsOneWidget);
    service.offline = false;
    await tester.tap(find.byTooltip('Retry radar'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Retry radar'), findsNothing);
    expect(
      tester.widget<GoogleMap>(find.byType(GoogleMap)).markers,
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Delivery uses a centered service title without a hero card', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: KhidmaTheme.light(), home: const DeliveryPage()),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<AppBar>(find.byType(AppBar)).centerTitle, isTrue);
    expect(find.text('Delivery'), findsOneWidget);
    expect(find.text('Anything,\ndelivered.'), findsNothing);
    expect(
      tester.getTopLeft(find.text('From where to where?')).dy,
      lessThan(tester.getTopLeft(find.text('What do you need?')).dy),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Delivery form remains usable with large text on a narrow phone',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 740),
              textScaler: TextScaler.linear(1.8),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: DeliveryRequestPage(
                  deliveryService: FakeDelivery(),
                  routesService: FakeRoutes(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('What do you need?'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Select locations first'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Empty job hint gives a clear next step without zero counters', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DriverJobHint(
            counts: List.generate(5, (_) => Stream.value(0)),
            onOpenJobs: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No new job requests'), findsOneWidget);
    expect(
      find.text('Tap to switch to Job mode and view jobs.'),
      findsOneWidget,
    );
    expect(find.textContaining('0 active'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
