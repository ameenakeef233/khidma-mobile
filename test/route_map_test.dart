import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/route_result.dart';
import 'package:fyptest/models/selected_location.dart';
import 'package:fyptest/services/route_preview_service.dart';
import 'package:fyptest/services/routes_service.dart';
import 'package:fyptest/widgets/activity_location_card.dart';
import 'package:fyptest/widgets/route_map.dart';

import 'support/fake_google_maps.dart';

const pickup = SelectedLocation(
  placeId: 'a',
  name: 'Pickup',
  address: '',
  latitude: 2.22,
  longitude: 102.45,
);
const destination = SelectedLocation(
  placeId: 'b',
  name: 'Destination',
  address: '',
  latitude: 2.25,
  longitude: 102.48,
);
const roadPoints = [
  LatLng(2.22, 102.45),
  LatLng(2.28, 102.42),
  LatLng(2.25, 102.48),
];
const road = RouteResult(
  distanceKm: 8,
  duration: '600s',
  encodedPolyline: '_rpLowhpR_vJnzDnzD_vJ',
);

class _Routes extends RoutesService {
  _Routes(SupabaseClient client) : super(client: client);
  int calls = 0;
  bool fail = false;
  RouteResult response = road;
  Future<RouteResult> Function(SelectedLocation, SelectedLocation)? handler;
  @override
  Future<RouteResult> computeRoute({
    required SelectedLocation pickup,
    required SelectedLocation destination,
  }) async {
    calls++;
    if (fail) throw const RoutesException('Offline');
    return handler?.call(pickup, destination) ?? response;
  }
}

void main() {
  late SupabaseClient client;
  late _Routes routes;
  late RoutePreviewService preview;
  setUp(() {
    useFakeGoogleMaps();
    client = SupabaseClient(
      'https://qa.invalid',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    routes = _Routes(client);
    preview = RoutePreviewService(routes: routes);
  });
  tearDown(() => client.dispose());

  Future<List<LatLng>> load() =>
      preview.load(pickup: pickup, destination: destination);

  test(
    'route geometry decodes Google E5 values and rejects incomplete data',
    () {
      expect(decodeRoutePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@'), [
        const LatLng(38.5, -120.2),
        const LatLng(40.7, -120.95),
        const LatLng(43.252, -126.453),
      ]);
      expect(decodeRoutePolyline(road.encodedPolyline), roadPoints);
      for (final invalid in [
        '',
        '_',
        '?',
        '_rpLowhpR_vJnzDnzD_v',
        '~~~~~~~?',
        'bad route',
      ]) {
        expect(decodeRoutePolyline(invalid), isEmpty, reason: invalid);
      }
    },
  );

  test(
    'simultaneous previews share one request and reuse a completed route',
    () async {
      final pending = Completer<RouteResult>();
      routes.handler = (_, _) => pending.future;
      final a = load(), b = load();
      expect(routes.calls, 1);
      pending.complete(road);
      expect(await a, roadPoints);
      expect(await b, roadPoints);
      expect(await load(), roadPoints);
      expect(routes.calls, 1);
    },
  );

  test(
    'preview cache expires and keeps opposite directions separate',
    () async {
      var clock = DateTime(2027);
      preview = RoutePreviewService(routes: routes, now: () => clock);
      await load();
      clock = clock.add(const Duration(minutes: 4));
      await load();
      expect(routes.calls, 1);
      clock = clock.add(const Duration(minutes: 1));
      await load();
      expect(routes.calls, 2);
      await preview.load(pickup: destination, destination: pickup);
      expect(routes.calls, 3);
    },
  );

  test('failed or empty geometry is not cached and can be retried', () async {
    routes.fail = true;
    await expectLater(load(), throwsA(isA<RoutesException>()));
    routes.fail = false;
    routes.response = const RouteResult(
      distanceKm: 1,
      duration: '60s',
      encodedPolyline: '',
    );
    await expectLater(load(), throwsA(isA<RoutesException>()));
    routes.response = road;
    expect(await load(), roadPoints);
    expect(routes.calls, 3);
  });

  Future<void> pumpMap(
    WidgetTester tester, {
    SelectedLocation? end = destination,
    String? encoded,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RouteMap(
          pickup: pickup,
          destination: end,
          previewService: preview,
          encodedPolyline: encoded,
        ),
      ),
    ),
  );

  testWidgets('detail preview renders the road path and fits its detour', (
    tester,
  ) async {
    await pumpMap(tester);
    await tester.pumpAndSettle();
    final map = tester.widget<GoogleMap>(find.byType(GoogleMap));
    expect(map.markers, hasLength(2));
    expect(map.polylines.single.points, roadPoints);
    final camera = lastFakeGoogleMaps!.cameraUpdates.last.toJson() as List;
    expect(camera[0], 'newLatLngBounds');
    expect(camera[1], [
      [2.22, 102.42],
      [2.28, 102.48],
    ]);
    expect(find.text('Loading route…'), findsNothing);
  });

  testWidgets('supplied route geometry is displayed without another request', (
    tester,
  ) async {
    await pumpMap(tester, encoded: road.encodedPolyline);
    await tester.pumpAndSettle();
    expect(routes.calls, 0);
    expect(
      tester.widget<GoogleMap>(find.byType(GoogleMap)).polylines.single.points,
      roadPoints,
    );
  });

  testWidgets(
    'one place or identical stops show a pin without requesting a route',
    (tester) async {
      await pumpMap(tester, end: null);
      await tester.pumpAndSettle();
      expect(routes.calls, 0);
      expect(
        tester.widget<GoogleMap>(find.byType(GoogleMap)).polylines,
        isEmpty,
      );
      await pumpMap(tester, end: pickup);
      await tester.pumpAndSettle();
      expect(routes.calls, 0);
      expect(find.text('Route unavailable'), findsNothing);
    },
  );

  testWidgets('failed route keeps pins, shows Retry, and then draws the road', (
    tester,
  ) async {
    routes.fail = true;
    await pumpMap(tester);
    await tester.pumpAndSettle();
    expect(find.text('Route unavailable'), findsOneWidget);
    var map = tester.widget<GoogleMap>(find.byType(GoogleMap));
    expect(map.markers, hasLength(2));
    expect(map.polylines, isEmpty);
    routes.fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    map = tester.widget<GoogleMap>(find.byType(GoogleMap));
    expect(map.polylines.single.points, roadPoints);
    expect(find.text('Route unavailable'), findsNothing);
  });

  testWidgets('expanded map reuses the road route with gestures enabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActivityLocationCard(
            pickup: pickup,
            destination: destination,
            previewService: preview,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final small = tester.widget<GoogleMap>(find.byType(GoogleMap));
    expect(small.polylines.single.points, roadPoints);
    expect(small.scrollGesturesEnabled, isFalse);
    await tester.tap(find.byTooltip('Expand map'));
    await tester.pumpAndSettle();
    final expanded = tester.widget<GoogleMap>(find.byType(GoogleMap).last);
    expect(expanded.polylines.single.points, roadPoints);
    expect(expanded.scrollGesturesEnabled, isTrue);
    expect(routes.calls, 1);
  });

  testWidgets('late route response cannot restore an old destination', (
    tester,
  ) async {
    final pending = Completer<RouteResult>();
    routes.handler = (_, _) => pending.future;
    await pumpMap(tester);
    await tester.pump();
    expect(find.text('Loading route…'), findsOneWidget);
    await pumpMap(tester, end: null);
    pending.complete(road);
    await tester.pumpAndSettle();
    final map = tester.widget<GoogleMap>(find.byType(GoogleMap));
    expect(map.markers, hasLength(1));
    expect(map.polylines, isEmpty);
    expect(find.text('Loading route…'), findsNothing);
  });

  testWidgets(
    'slow routing ends with a retry action without fabricating a line',
    (tester) async {
      final pending = Completer<RouteResult>();
      routes.handler = (_, _) => pending.future;
      await pumpMap(tester);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      expect(
        tester.widget<GoogleMap>(find.byType(GoogleMap)).polylines,
        isEmpty,
      );
      pending.complete(road);
      await tester.pump();
      expect(
        tester.widget<GoogleMap>(find.byType(GoogleMap)).polylines,
        isEmpty,
      );
      routes.handler = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<GoogleMap>(find.byType(GoogleMap))
            .polylines
            .single
            .points,
        roadPoints,
      );
    },
  );

  testWidgets(
    'route error remains readable on narrow screens with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      routes.fail = true;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: RouteMap(
                pickup: pickup,
                destination: destination,
                previewService: preview,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Retry'), findsOneWidget);
    },
  );
}
