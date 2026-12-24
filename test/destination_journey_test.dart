import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/carpool_booking.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/models/selected_location.dart';
import 'package:fyptest/models/transport_booking.dart';
import 'package:fyptest/models/delivery_request.dart';
import 'package:fyptest/pages/carpool_page.dart';
import 'package:fyptest/pages/transport_hub_page.dart';
import 'package:fyptest/widgets/transport_departures.dart';
import 'package:fyptest/widgets/campus_recent_places.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/booking_service.dart';
import 'package:fyptest/services/carpool_service.dart';
import 'package:fyptest/services/destination_carpool_service.dart';
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/services/places_service.dart';
import 'package:fyptest/widgets/home_destination_search.dart';
import 'package:fyptest/widgets/home_marketplace_section.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/location_autocomplete_field.dart';
import 'package:fyptest/widgets/passenger_journey_gate.dart';
import 'package:fyptest/widgets/solo_ride_review.dart';
import 'package:fyptest/widgets/home_active_dashboard.dart';
import 'package:fyptest/widgets/driver_location_broadcaster.dart';

import 'carpool_service_test.dart' show clientFor;

const destination = SelectedLocation(
  placeId: 'mall',
  name: 'Jasin Shopping Centre',
  address: 'Jasin, Melaka',
  latitude: 2.22,
  longitude: 102.45,
);
const pickup = SelectedLocation(
  placeId: 'campus',
  name: 'UiTM Jasin',
  address: 'Main gate',
  latitude: 2.221,
  longitude: 102.453,
);
final now = DateTime.utc(2026, 12, 12, 10);
List<Map<String, dynamic>> recentRows = [];
CarpoolRide ride(
  String id, {
  double lat = 2.22,
  double lng = 102.45,
  int seats = 2,
  int minutes = 60,
  String status = 'open',
  String driver = 'other',
  double fare = 3,
}) => CarpoolRide(
  id: id,
  driverId: driver,
  pickupName: 'Campus gate',
  pickupLat: 2.221,
  pickupLng: 102.453,
  destinationName: id,
  destinationLat: lat,
  destinationLng: lng,
  departureAt: now.add(Duration(minutes: minutes)),
  totalSeats: 3,
  seatsRemaining: seats,
  pricePerSeat: fare,
  status: status,
  createdAt: now,
);
CarpoolRide upcoming(
  String id, {
  int seats = 2,
  String status = 'open',
  String driver = 'other',
  int minutes = 120,
  DateTime? clock,
}) => CarpoolRide(
  id: id,
  driverId: driver,
  pickupName: 'Campus gate',
  pickupLat: 2.221,
  pickupLng: 102.453,
  destinationName: id,
  destinationLat: 2.22,
  destinationLng: 102.45,
  departureAt: (clock ?? DateTime.now()).add(Duration(minutes: minutes)),
  totalSeats: 3,
  seatsRemaining: seats,
  pricePerSeat: 3,
  status: status,
  createdAt: now,
);

class Matches extends DestinationCarpoolService {
  Matches(this.answer);
  Future<List<DestinationCarpoolMatch>> Function(SelectedLocation) answer;
  int calls = 0;
  @override
  Future<List<DestinationCarpoolMatch>> findMatches(SelectedLocation d) {
    calls++;
    return answer(d);
  }
}

class Places extends PlacesService {
  @override
  Future<List<PlaceSuggestion>> autocomplete({
    required String input,
    required String sessionToken,
    required double latitude,
    required double longitude,
  }) async => [
    const PlaceSuggestion(
      placeId: 'mall',
      name: 'Jasin Shopping Centre',
      address: 'Jasin, Melaka',
      distanceMeters: 300,
    ),
  ];
  @override
  Future<SelectedLocation> getPlaceDetails(String id) async => destination;
}

class Solo extends BookingService {
  Stream<List<TransportBooking>> Function() source = () => Stream.value([]);
  @override
  Stream<List<TransportBooking>> watchMyBookingsAsRider() => source();
}

class Pool extends CarpoolService {
  Stream<List<CarpoolRide>> Function() source = () => Stream.value([]);
  List<CarpoolBooking> bookings = [];
  CarpoolRide? current;
  @override
  String? get currentUserId => 'me';
  @override
  Stream<List<CarpoolRide>> watchAvailableRides() => source();
  @override
  Stream<List<CarpoolBooking>> watchMyBookingsAsRider() =>
      Stream.value(bookings);
  @override
  Stream<CarpoolRide?> watchRide(String id) => Stream.value(current);
}

class Market extends MarketplaceService {
  List<MarketplaceListing> items = [];
  bool fail = false;
  @override
  Stream<List<MarketplaceListing>> watchListings() =>
      fail ? Stream.error(Exception('offline')) : Stream.value(items);
}

MarketplaceListing listing(String name, {String status = 'available'}) =>
    MarketplaceListing(
      id: name,
      sellerId: 'seller',
      name: name,
      price: 12,
      location: 'UiTM Jasin',
      status: status,
      dealMethod: 'meetup',
      createdAt: now,
    );
Widget shell(Widget child, {double scale = 1}) => MaterialApp(
  theme: KhidmaTheme.light(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(body: child),
);
void select(WidgetTester tester, SelectedLocation place) => tester
    .widget<LocationAutocompleteField>(find.byType(LocationAutocompleteField))
    .onSelected(place);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => call.method == 'getAll' ? <String, Object>{} : true,
        );
    await Supabase.initialize(
      url: 'https://qa.invalid',
      publishableKey: 'test-key',
      httpClient: MockClient(
        (r) async => http.Response(
          jsonEncode(
            r.url.path == '/rest/v1/transport_bookings' ? recentRows : [],
          ),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        ),
      ),
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
    );
    final identity = await clientFor(
      (r) async => http.Response(
        '[]',
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      ),
    );
    await Supabase.instance.client.auth.recoverSession(
      jsonEncode(identity.auth.currentSession!.toJson()),
    );
    await identity.dispose();
  });
  tearDownAll(() => Supabase.instance.dispose());
  test('Destination matches use real distance, seat availability, departure and ownership', () {
    final found = rankDestinationCarpools(
      [
        ride('far', lat: 2.3),
        ride('near', lat: 2.2201),
        ride('closest'),
        ride('full', seats: 0),
        ride('cancelled', status: 'cancelled'),
        ride('soon', minutes: 5),
        ride('past', minutes: -1),
        ride('tomorrow', minutes: 1441),
        ride('own', driver: 'me'),
        ride('invalid', lat: double.nan),
        ride('negative fare', fare: -1),
      ],
      destination,
      now: now,
      excludeDriverId: 'me',
    );
    expect(found.map((m) => m.ride.id), ['closest', 'near']);
    expect(found.last.dropoffDistanceKm, lessThan(.02));
    expect(
      rankDestinationCarpools(
        [ride('later', minutes: 1500)],
        destination,
        now: now,
        departureWindow: null,
      ),
      hasLength(1),
    );
  });
  test(
    'Matching orders proximity, departure then fare and handles date line',
    () {
      expect(
        rankDestinationCarpools(
          [
            ride('late', minutes: 120),
            ride('expensive', fare: 5),
            ride('cheap', fare: 1),
          ],
          destination,
          now: now,
        ).map((m) => m.ride.id),
        ['cheap', 'expensive', 'late'],
      );
      expect(
        destinationDistanceKm(0, 179.999, 0, -179.999),
        closeTo(.2224, .001),
      );
      expect(destinationDistanceKm(91, 0, 0, 0), double.infinity);
    },
  );
  test(
    'Home discovery reads candidates without booking, joining or writing',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((r) async {
        calls.add(r);
        return http.Response(
          jsonEncode([
            {
              'id': 'match',
              'driver_id': 'other',
              'pickup_name': 'Gate',
              'destination_name': 'Mall',
              'destination_lat': 2.22,
              'destination_lng': 102.45,
              'departure_at': now
                  .add(const Duration(hours: 1))
                  .toIso8601String(),
              'seats_remaining': 2,
              'total_seats': 3,
              'price_per_seat': 3,
              'status': 'open',
              'created_at': now.toIso8601String(),
            },
          ]),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      expect(
        await DestinationCarpoolService(
          client: client,
          clock: () => now,
        ).findMatches(destination),
        hasLength(1),
      );
      expect(calls, hasLength(1));
      expect(calls.single.method, 'GET');
      expect(calls.single.url.path, '/rest/v1/carpool_rides');
      final q = calls.single.url.queryParametersAll;
      expect(q['status'], ['eq.open']);
      expect(q['seats_remaining'], ['gt.0']);
      expect(q['departure_at'], hasLength(2));
      expect(q['destination_lat'], hasLength(2));
      expect(q['driver_id'], ['neq.qa-rider']);
    },
  );
  testWidgets(
    'Autocomplete selection without GPS carries destination to solo if no seats',
    (tester) async {
      SelectedLocation? opened;
      await tester.pumpWidget(
        shell(
          HomeDestinationSearch(
            matchService: Matches((_) async => []),
            placesService: Places(),
            onSolo: (p) => opened = p,
          ),
        ),
      );
      expect(find.text('Use current location'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Jasin');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      await tester.tap(find.text('Jasin Shopping Centre'));
      await tester.pumpAndSettle();
      expect(opened, same(destination));
      expect(find.text('A seat going your way'), findsNothing);
    },
  );
  for (final choice in [true, false]) {
    testWidgets(
      'Matching carpool is only routed after explicit ${choice ? 'carpool' : 'solo'} choice',
      (tester) async {
        final matches = [
          DestinationCarpoolMatch(
            ride: upcoming('Mall'),
            dropoffDistanceKm: .2,
          ),
        ];
        SelectedLocation? solo, pool;
        await tester.pumpWidget(
          shell(
            HomeDestinationSearch(
              matchService: Matches((_) async => matches),
              placesService: Places(),
              onSolo: (p) => solo = p,
              onCarpool: (p, m) {
                pool = p;
                expect(m, same(matches));
              },
            ),
          ),
        );
        select(tester, destination);
        await tester.pumpAndSettle();
        expect(solo, isNull);
        expect(pool, isNull);
        expect(find.text('A seat going your way'), findsOneWidget);
        await tester.tap(
          find.text(
            choice ? 'View matching carpools' : 'Continue with private ride',
          ),
        );
        await tester.pumpAndSettle();
        expect(choice ? pool : solo, same(destination));
        expect(choice ? solo : pool, isNull);
      },
    );
  }
  testWidgets(
    'Discovery failure preserves destination and offers retry or solo',
    (tester) async {
      SelectedLocation? opened;
      final service = Matches((_) async => throw Exception('offline'));
      await tester.pumpWidget(
        shell(
          HomeDestinationSearch(
            matchService: service,
            placesService: Places(),
            onSolo: (p) => opened = p,
          ),
        ),
      );
      select(tester, destination);
      await tester.pumpAndSettle();
      expect(opened, isNull);
      expect(find.textContaining('Couldn’t check carpools'), findsOneWidget);
      service.answer = (_) async => [];
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(service.calls, 2);
      expect(opened, same(destination));
    },
  );
  testWidgets('Late lookup cannot overwrite an edited destination', (
    tester,
  ) async {
    final pending = Completer<List<DestinationCarpoolMatch>>();
    SelectedLocation? opened;
    await tester.pumpWidget(
      shell(
        HomeDestinationSearch(
          matchService: Matches((_) => pending.future),
          placesService: Places(),
          onSolo: (p) => opened = p,
        ),
      ),
    );
    select(tester, destination);
    await tester.pump();
    tester
        .widget<LocationAutocompleteField>(
          find.byType(LocationAutocompleteField),
        )
        .onChanged!();
    pending.complete([]);
    await tester.pumpAndSettle();
    expect(opened, isNull);
    expect(find.text('Review ride options'), findsNothing);
  });
  testWidgets(
    'Journey recovery blocks a new booking on error and retries safely',
    (tester) async {
      final solo = Solo()..source = () => Stream.error(Exception('offline'));
      final pool = Pool();
      await tester.pumpWidget(
        shell(
          PassengerJourneyGate(
            bookingService: solo,
            carpoolService: pool,
            builder: (_, active) =>
                Text(active == null ? 'New journey' : 'Active journey'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('New journey'), findsNothing);
      expect(find.text('Unable to check your current trip'), findsOneWidget);
      solo.source = () => Stream.value([]);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('New journey'), findsOneWidget);
    },
  );
  testWidgets('Active solo journey resumes rather than opening another form', (
    tester,
  ) async {
    final active = TransportBooking(
      id: 'solo',
      riderId: 'me',
      pickupName: 'Gate',
      pickupLat: 2.22,
      pickupLng: 102.45,
      destinationName: 'Mall',
      distanceKm: 3,
      fare: 4,
      status: 'accepted',
      paymentStatus: 'unpaid',
      scheduledAt: now,
    );
    final solo = Solo()..source = () => Stream.value([active]);
    TransportBooking? shown;
    await tester.pumpWidget(
      shell(
        PassengerJourneyGate(
          bookingService: solo,
          carpoolService: Pool(),
          builder: (_, value) {
            shown = value;
            return const Text('Recovered');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(shown, same(active));
  });
  testWidgets(
    'Missing active carpool fails closed; completed parent allows new journey',
    (tester) async {
      final pool = Pool()
        ..bookings = [
          CarpoolBooking(
            id: 'b',
            rideId: 'r',
            riderId: 'me',
            seatsRequested: 1,
            status: 'accepted',
            paymentStatus: 'unpaid',
            createdAt: now,
          ),
        ];
      await tester.pumpWidget(
        shell(
          PassengerJourneyGate(
            bookingService: Solo(),
            carpoolService: pool,
            builder: (_, active) => const Text('New journey'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('New journey'), findsNothing);
      pool.current = upcoming('r', status: 'completed');
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('New journey'), findsOneWidget);
    },
  );
  testWidgets(
    'Carpool page filters destination and updates when last seat disappears',
    (tester) async {
      final changes = StreamController<List<CarpoolRide>>.broadcast();
      final pool = Pool()..source = () => changes.stream;
      SelectedLocation? solo;
      CarpoolRide? reviewed;
      await tester.pumpWidget(
        shell(
          CarpoolPage(
            initialDestination: destination,
            carpoolService: pool,
            bookingService: Solo(),
            placesService: Places(),
            onSolo: (p) => solo = p,
            onRide: (r) => reviewed = r,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      changes.add([upcoming('Nearby')]);
      await tester.pumpAndSettle();
      expect(find.text('1 carpool near your destination'), findsOneWidget);
      await tester.ensureVisible(find.text('Review ride'));
      await tester.tap(find.text('Review ride'));
      expect(reviewed?.id, 'Nearby');
      changes.add([upcoming('Nearby', seats: 0)]);
      await tester.pumpAndSettle();
      expect(find.text('No matching seats right now.'), findsOneWidget);
      await tester.ensureVisible(
        find.text('Prefer your own ride? Book a private ride'),
      );
      await tester.tap(find.text('Prefer your own ride? Book a private ride'));
      expect(solo, same(destination));
      await tester.pumpWidget(const SizedBox());
      await changes.close();
    },
  );
  testWidgets(
    'Marketplace Home cards hide sold items and open correct listing and browse routes',
    (tester) async {
      final market = Market()
        ..items = [listing('Study lamp'), listing('Sold item', status: 'sold')];
      MarketplaceListing? opened;
      var browsed = 0;
      await tester.pumpWidget(
        shell(
          SingleChildScrollView(
            child: HomeMarketplaceSection(
              service: market,
              onBrowseAll: () => browsed++,
              onListing: (l) => opened = l,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Study lamp'), findsOneWidget);
      expect(find.text('Sold item'), findsNothing);
      await tester.tap(find.text('Study lamp'));
      expect(opened?.id, 'Study lamp');
      await tester.tap(find.text('See all'));
      expect(browsed, 1);
    },
  );
  testWidgets('Marketplace errors retry and large text cards remain usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final market = Market()..fail = true;
    await tester.pumpWidget(
      shell(
        SingleChildScrollView(
          child: HomeMarketplaceSection(service: market, onBrowseAll: () {}),
        ),
        scale: 2,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unable to load'), findsOneWidget);
    market
      ..fail = false
      ..items = [listing('Study lamp for a long night of campus work')];
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Study lamp'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Driver dashboard tracks delivery and carpool assignments without visiting Jobs',
    (tester) async {
      final deliveries = StreamController<List<DeliveryRequest>>.broadcast();
      final rides = StreamController<List<CarpoolRide>>.broadcast();
      final sources = HomeDashboardStreams(
        customerSolo: Stream.value([]),
        customerDelivery: Stream.value([]),
        customerCarpool: Stream.value([]),
        driverSolo: Stream.value([]),
        driverDelivery: deliveries.stream,
        driverCarpool: rides.stream,
        ride: (_) => Stream.value(null),
      );
      await tester.pumpWidget(
        shell(
          SingleChildScrollView(
            child: HomeActiveDashboard(
              userId: 'other',
              isDriver: true,
              showCustomer: false,
              streams: sources,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      deliveries.add([
        DeliveryRequest(
          id: 'delivery',
          riderId: 'rider',
          driverId: 'other',
          pickupName: 'Shop',
          pickupLat: 2.22,
          pickupLng: 102.45,
          destinationName: 'Campus',
          category: 'parcel',
          instructions: '',
          distanceKm: 2,
          fare: 5,
          status: 'accepted',
          paymentStatus: 'unpaid',
          createdAt: now,
        ),
      ]);
      rides.add([]);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DriverLocationBroadcaster>(
              find.byType(DriverLocationBroadcaster),
            )
            .enabled,
        isTrue,
      );
      deliveries.add([]);
      rides.add([upcoming('pool', status: 'in_progress')]);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DriverLocationBroadcaster>(
              find.byType(DriverLocationBroadcaster),
            )
            .enabled,
        isTrue,
      );
      rides.add([]);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DriverLocationBroadcaster>(
              find.byType(DriverLocationBroadcaster, skipOffstage: false),
            )
            .enabled,
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
      await deliveries.close();
      await rides.close();
    },
  );
  testWidgets(
    'Delivery stays available from the shared hub during an active private ride',
    (tester) async {
      final active = TransportBooking(
        id: 'existing-solo',
        riderId: 'me',
        pickupName: 'Gate',
        pickupLat: 2.22,
        pickupLng: 102.45,
        destinationName: 'Mall',
        distanceKm: 3,
        fare: 4,
        status: 'accepted',
        paymentStatus: 'unpaid',
        scheduledAt: now,
      );
      var deliveriesOpened = 0;
      await tester.pumpWidget(
        shell(
          TransportHubPage(
            bookingService: Solo()..source = () => Stream.value([active]),
            carpoolService: Pool(),
            placesService: Places(),
            matchService: Matches((_) async => []),
            onDelivery: () => deliveriesOpened++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Private Ride'), findsOneWidget);
      expect(find.text('Carpool'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Delivery').hitTestable(),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Delivery'));
      expect(deliveriesOpened, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 12));
      await tester.runAsync(() async {
        await Supabase.instance.client.removeAllChannels();
        await Supabase.instance.client.realtime.disconnect();
      });
      await tester.pump();
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'Transport discovery keeps ride actions and notifications usable at text scale $scale',
      (tester) async {
        tester.view.physicalSize = Size(scale == 1 ? 390 : 320, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var solo = 0, pool = 0, delivery = 0;
        await tester.pumpWidget(
          shell(
            TransportHubPage(
              bookingService: Solo(),
              carpoolService: Pool(),
              placesService: Places(),
              matchService: Matches((_) async => []),
              onSolo: (_) => solo++,
              onCarpool: () => pool++,
              onDelivery: () => delivery++,
            ),
            scale: scale,
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Where to?'),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Where to?'), findsOneWidget);
        expect(find.byTooltip('Notifications'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Private Ride').hitTestable(),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Private Ride'));
        expect(solo, 1);
        await tester.scrollUntilVisible(
          find.text('Carpool').hitTestable(),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Carpool'));
        expect(pool, 1);
        await tester.scrollUntilVisible(
          find.text('Delivery').hitTestable(),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Delivery'));
        expect(delivery, 1);
        await tester.scrollUntilVisible(
          find.text('Carpool board').hitTestable(),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.pumpAndSettle();
        expect(find.text('No upcoming carpools'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 12));
        await tester.runAsync(() async {
          await Supabase.instance.client.removeAllChannels();
          await Supabase.instance.client.realtime.disconnect();
        });
        await tester.pump();
      },
    );
  }
  testWidgets(
    'Recent destination cards retain coordinates, deduplicate and fit enlarged text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      recentRows = [
        {
          'destination_name': 'A longer recent destination around the campus',
          'destination_lat': 2.22,
          'destination_lng': 102.45,
        },
        {
          'destination_name': 'Duplicate',
          'destination_lat': 2.22,
          'destination_lng': 102.45,
        },
      ];
      addTearDown(() => recentRows = []);
      SelectedLocation? opened;
      await tester.pumpWidget(
        shell(
          SingleChildScrollView(
            child: CampusRecentPlaces(
              compact: true,
              service: CampusService(invalidations: const Stream.empty()),
              onSelected: (p) => opened = p,
            ),
          ),
          scale: 2,
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Saved & recent places'), findsOneWidget);
      expect(find.text('Duplicate'), findsNothing);
      expect(find.byTooltip('Save destination'), findsOneWidget);
      await tester.tap(
        find.text('A longer recent destination around the campus'),
      );
      expect(opened?.latitude, 2.22);
      expect(opened?.longitude, 102.45);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Departure discovery filters stale, full, own and later rides and opens the actual ride',
    (tester) async {
      final clock = DateTime(2026, 12, 25, 10);
      final changes = StreamController<List<CarpoolRide>>.broadcast();
      final service = Pool()..source = () => changes.stream;
      CarpoolRide? opened;
      var browsed = 0;
      await tester.pumpWidget(
        shell(
          SingleChildScrollView(
            child: TransportDepartures(
              service: service,
              now: () => clock,
              onBrowse: () => browsed++,
              onRide: (r) => opened = r,
            ),
          ),
        ),
      );
      await tester.pump();
      changes.add([
        upcoming('Later', clock: clock, minutes: 90),
        upcoming('Earliest', clock: clock, minutes: 30),
        upcoming('Full', clock: clock, seats: 0),
        upcoming('Too soon', clock: clock, minutes: 5),
        upcoming('Own', clock: clock, driver: 'me'),
        upcoming('Tomorrow', clock: clock, minutes: 1500),
        upcoming('Cancelled', clock: clock, status: 'cancelled'),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Earliest'), findsOneWidget);
      expect(find.text('Later'), findsOneWidget);
      for (final text in ['Full', 'Too soon', 'Own', 'Tomorrow', 'Cancelled']) {
        expect(find.text(text), findsNothing);
      }
      expect(
        tester.getTopLeft(find.text('Earliest')).dy,
        lessThan(tester.getTopLeft(find.text('Later')).dy),
      );
      await tester.tap(find.text('Earliest'));
      expect(opened?.id, 'Earliest');
      await tester.tap(find.text('View all'));
      expect(browsed, 1);
      changes.add([upcoming('Earliest', clock: clock, seats: 0)]);
      await tester.pumpAndSettle();
      expect(find.text('Earliest'), findsNothing);
      expect(find.text('No upcoming carpools'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await changes.close();
    },
  );
  testWidgets(
    'Departure failure retries without claiming that no rides exist',
    (tester) async {
      final service = Pool()..source = () => Stream.error(Exception('offline'));
      await tester.pumpWidget(
        shell(
          SingleChildScrollView(
            child: TransportDepartures(
              service: service,
              onBrowse: () {},
              onRide: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t check departures'), findsOneWidget);
      expect(find.text('No upcoming carpools'), findsNothing);
      service.source = () => Stream.value([upcoming('Recovered')]);
      await tester.tap(find.text('Retry departures'));
      await tester.pumpAndSettle();
      expect(find.text('Recovered'), findsOneWidget);
    },
  );
  testWidgets(
    'Private Ride review carries route and fare, edit does not confirm and confirm is explicit',
    (tester) async {
      bool? result;
      await tester.pumpWidget(
        shell(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showModalBottomSheet<bool>(
                  context: context,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (_) => const SoloRideReview(
                    pickup: pickup,
                    destination: destination,
                    distanceKm: 3.2,
                    fare: 5,
                    pickupTime: 'ASAP',
                  ),
                );
              },
              child: const Text('Review'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.text(destination.name), findsOneWidget);
      expect(find.text('RM 5.00'), findsOneWidget);
      expect(result, isNull);
      await tester.tap(find.text('Edit trip'));
      await tester.pumpAndSettle();
      expect(result, false);
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm & find driver'));
      await tester.pumpAndSettle();
      expect(result, true);
    },
  );
}
