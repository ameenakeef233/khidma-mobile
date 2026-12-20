import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/campus_pickup_area.dart';
import 'package:fyptest/models/selected_location.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/models/route_result.dart';
import 'package:fyptest/pages/delivery_request_page.dart';
import 'package:fyptest/services/delivery_service.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/routes_service.dart';
import 'package:fyptest/services/places_service.dart';
import 'package:fyptest/widgets/location_autocomplete_field.dart';
import 'package:fyptest/widgets/campus_radar_results.dart';

import 'carpool_service_test.dart' show clientFor;

const area = CampusPickupArea(
  name: 'QA Campus',
  south: 2.48,
  west: 102.85,
  north: 2.51,
  east: 102.88,
);
const inside = SelectedLocation(
  placeId: 'cafe',
  name: 'Campus Cafe',
  address: '',
  latitude: 2.49,
  longitude: 102.86,
);
const outside = SelectedLocation(
  placeId: 'shop',
  name: 'Town Shop',
  address: '',
  latitude: 2.6,
  longitude: 102.9,
);
SupabaseClient fakeClient() => SupabaseClient(
  'https://qa.invalid',
  'test-key',
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

class FakeDelivery extends DeliveryService {
  FakeDelivery() : super(client: fakeClient());
  @override
  Future<CampusPickupArea?> pickupArea() async => area;
}

class FakeRoutes extends RoutesService {
  FakeRoutes() : super(client: fakeClient());
  @override
  Future<RouteResult> computeRoute({
    required SelectedLocation pickup,
    required SelectedLocation destination,
  }) async =>
      const RouteResult(distanceKm: 3, duration: '5 min', encodedPolyline: '');
}

class ScopedPlaces extends PlacesService {
  ScopedPlaces() : super(client: fakeClient());
  @override
  Future<List<PlaceSuggestion>> autocomplete({
    required String input,
    required String sessionToken,
    required double latitude,
    required double longitude,
  }) async => const [
    PlaceSuggestion(
      placeId: 'cafe',
      name: 'Campus Cafe',
      address: '',
      distanceMeters: 0,
    ),
    PlaceSuggestion(
      placeId: 'shop',
      name: 'Town Shop',
      address: '',
      distanceMeters: 10,
    ),
  ];
  @override
  Future<SelectedLocation> getPlaceDetails(String id) async =>
      id == 'cafe' ? inside : outside;
}

void main() {
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => call.method == 'getAll' ? <String, Object>{} : true,
        );
    await Supabase.initialize(
      url: 'https://qa.invalid',
      publishableKey: 'test-key',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  test('Radar fails closed against the legacy private-location feed', () async {
    final client = await clientFor(
      (r) async => r.url.path.endsWith('campus_radar_version')
          ? http.Response(
              '4',
              200,
              request: r,
              headers: {'content-type': 'application/json'},
            )
          : http.Response(
              jsonEncode([
                {
                  'kind': 'carpool',
                  'title': 'Legacy pickup',
                  'lat': 2.49,
                  'lng': 102.86,
                },
                {
                  'kind': 'delivery',
                  'details': {'pickup': 'Private address'},
                },
                {
                  'kind': 'listing',
                  'details': {'item_location': 'Public library'},
                },
              ]),
              200,
              request: r,
              headers: {'content-type': 'application/json'},
            ),
    );
    addTearDown(client.dispose);
    final rows = await CampusService(client: client)
        .radar(2.48, 102.85, 2.51, 102.88);
    expect(rows.length, 1);
    expect(rows.single['kind'], 'listing');
  });
  test('campus scope validates boundaries and invalid coordinates', () {
    expect(area.accepts(inside, 'inside'), true);
    expect(area.accepts(outside, 'inside'), false);
    expect(area.accepts(inside, 'outside'), false);
    expect(area.accepts(outside, 'outside'), true);
    expect(
      area.accepts(
        const SelectedLocation(
          placeId: 'bad',
          name: '',
          address: '',
          latitude: double.nan,
          longitude: 0,
        ),
        'outside',
      ),
      false,
    );
  });
  test(
    'delivery payload separates food names and additional instructions',
    () async {
      final client = await clientFor((r) async {
        final data = jsonDecode(r.body);
        expect(data['food_items'], ['Chicken rice', 'Iced tea']);
        expect(data['instructions'], '2 rice, no spicy');
        expect(data['pickup_scope'], 'inside');
        expect(data['pickup_place_id'], 'cafe');
        return http.Response(
          '{"id":"qa"}',
          201,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      await DeliveryService(client: client).createRequest(
        pickupName: 'Cafe',
        pickupLat: 2.49,
        pickupLng: 102.86,
        destinationName: 'Gate',
        destinationLat: 2.5,
        destinationLng: 102.87,
        category: 'food',
        instructions: '2 rice, no spicy',
        distanceKm: 3,
        fare: 5,
        pickupScope: 'inside',
        pickupPlaceId: 'cafe',
        foodItems: ['Chicken rice', 'Iced tea'],
      );
    },
  );
  test(
    'runner summary includes food items and preserves legacy instructions',
    () {
      final row = {
        'id': 'qa',
        'rider_id': 'qa',
        'created_at': '2026-12-10T00:00:00Z',
        'instructions': 'No spicy',
      };
      expect(DeliveryRequest.fromMap(row).runnerSummary, 'No spicy');
      expect(
        DeliveryRequest.fromMap({
          ...row,
          'food_items': ['Rice'],
        }).runnerSummary,
        'Rice · No spicy',
      );
    },
  );
  for (final scope in ['inside', 'outside']) {
    testWidgets(
      '$scope suggestions exclude locations across the campus boundary',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LocationAutocompleteField(
                label: 'Pickup',
                icon: Icons.place,
                placesService: ScopedPlaces(),
                currentLatitude: 2.49,
                currentLongitude: 102.86,
                locationFilter: (p) => area.accepts(p, scope),
                onSelected: (_) {},
              ),
            ),
          ),
        );
        await tester.enterText(find.byType(TextField), 'Cafe');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(
          find.text(scope == 'inside' ? 'Campus Cafe' : 'Town Shop'),
          findsOneWidget,
        );
        expect(
          find.text(scope == 'inside' ? 'Town Shop' : 'Campus Cafe'),
          findsNothing,
        );
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'editing selected location immediately invalidates parent selection',
    (tester) async {
      var invalidations = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LocationAutocompleteField(
              label: 'Pickup',
              icon: Icons.place,
              selectedLocation: inside,
              placesService: ScopedPlaces(),
              onChanged: () => invalidations++,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'x');
      expect(invalidations, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('changing campus selector clears pickup and existing route', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DeliveryRequestPage(
              deliveryService: FakeDelivery(),
              routesService: FakeRoutes(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Food items'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('From where to where?')).dy,
      lessThan(tester.getTopLeft(find.text('What do you need?')).dy),
    );
    expect(find.text('Additional instructions (optional)'), findsOneWidget);
    final fields = find.byType(LocationAutocompleteField);
    tester.widget<LocationAutocompleteField>(fields.at(0)).onSelected(inside);
    tester.widget<LocationAutocompleteField>(fields.at(1)).onSelected(outside);
    await tester.pumpAndSettle();
    expect(
      tester.widget<LocationAutocompleteField>(fields.first).selectedLocation,
      inside,
    );
    await tester.ensureVisible(find.text('Outside Campus'));
    await tester.tap(find.text('Outside Campus'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<LocationAutocompleteField>(fields.first).selectedLocation,
      isNull,
    );
    expect(find.text('Select locations first'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Radar results expose only requested public details and fit narrow large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: Scaffold(
            body: CampusRadarResults(
              controller: controller,
              onSelect: (_) {},
              onRefresh: () {},
              rows: [
                {
                  'id': '1',
                  'kind': 'carpool',
                  'title': 'Available carpool',
                  'details': {
                    'pickup': 'Public gate',
                    'destination': 'Public station',
                    'departure_at': '2026-12-11T08:00:00Z',
                    'fare': 4,
                    'seats_remaining': 3,
                  },
                },
                {
                  'id': '2',
                  'kind': 'listing',
                  'title': 'Textbook',
                  'details': {
                    'description': 'Good condition',
                    'price': 12,
                    'item_location': 'Public library',
                  },
                },
                {
                  'id': '3',
                  'kind': 'delivery',
                  'title': 'Public cafe',
                  'details': {
                    'completed_requests': 12,
                    'popular_items': [
                      {'name': 'Rice', 'requests': 8},
                    ],
                  },
                },
                {'id': '4', 'kind': 'delivery', 'title': 'PRIVATE ORDER'},
              ],
            ),
          ),
        ),
      );
      expect(find.text('Available Carpool'), findsOneWidget);
      expect(find.text('Destination · Public station'), findsOneWidget);
      expect(find.textContaining('Public gate'), findsNothing);
      expect(find.textContaining('Public station'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Public cafe'), 250);
      expect(find.text('Delivery Pickup Hotspots'), findsOneWidget);
      expect(find.text('PRIVATE ORDER'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
