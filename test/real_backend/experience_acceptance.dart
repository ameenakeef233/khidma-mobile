// Native UI smoke and actual service lifecycles against isolated PostgreSQL.
// No payment, SOS, email, account deletion or outbound message is triggered.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/navigation/main_navigation.dart';
import 'package:fyptest/pages/explore_page.dart';
import 'package:fyptest/pages/loginpage.dart';
import 'package:fyptest/pages/registerpage.dart';
import 'package:fyptest/pages/register_driver_page.dart';
import 'package:fyptest/pages/marketplacepage.dart';
import 'package:fyptest/pages/add_listing_page.dart';
import 'package:fyptest/pages/edit_listing_page.dart';
import 'package:fyptest/pages/listing_detail_page.dart';
import 'package:fyptest/pages/my_listings_page.dart';
import 'package:fyptest/pages/wishlist_page.dart';
import 'package:fyptest/pages/transportpage.dart';
import 'package:fyptest/pages/post_carpool_ride_page.dart';
import 'package:fyptest/pages/edit_carpool_ride_page.dart';
import 'package:fyptest/pages/carpool_ride_detail_page.dart';
import 'package:fyptest/pages/carpool_slot_passengers_page.dart';
import 'package:fyptest/pages/delivery_page.dart';
import 'package:fyptest/pages/delivery_detail_page.dart';
import 'package:fyptest/pages/delivery_finding_runner_page.dart';
import 'package:fyptest/pages/my_activity_page.dart';
import 'package:fyptest/pages/driver_jobs_page.dart';
import 'package:fyptest/pages/earnings_detail_page.dart';
import 'package:fyptest/pages/notifications_page.dart';
import 'package:fyptest/pages/chatbot_page.dart';
import 'package:fyptest/pages/community_page.dart';
import 'package:fyptest/pages/campus_private_share_page.dart';
import 'package:fyptest/services/carpool_service.dart';
import 'package:fyptest/services/booking_service.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/app_overlay.dart';
import 'package:fyptest/pages/campus_radar_page.dart';

import 'local_session.dart';
import 'acceptance.dart' show RealBackendBinding;

void main() {
  RealBackendBinding();
  late SupabaseClient driver, rider;
  late CarpoolRide ride;
  late MarketplaceListing listing;
  late String deliveryId;
  setUpAll(() async {
    await initializeLocalBackend();
    driver = Supabase.instance.client;
    rider = await localClient('2');
    await driver
        .from('carpool_rides')
        .update({'status': 'cancelled'})
        .eq('notes', 'LOCAL EXPERIENCE QA')
        .inFilter('status', ['open', 'full']);
    final rideRow = await driver
        .from('carpool_rides')
        .select()
        .limit(1)
        .single();
    ride = CarpoolRide.fromMap(rideRow);
    final listingRow = await driver
        .from('marketplace_listings')
        .select()
        .limit(1)
        .single();
    listing = MarketplaceListing.fromMap(listingRow);
    final delivery = await driver
        .from('delivery_requests')
        .select('id')
        .limit(1)
        .single();
    deliveryId = delivery['id'] as String;
  });
  tearDownAll(() async {
    await rider.dispose();
  });

  Future<void> page(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        navigatorKey: appNavigatorKey,
        home: child,
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  testWidgets('native main navigation keeps all five campus tabs usable', (
    tester,
  ) async {
    await page(tester, const MainNavigation());
    for (final label in ['Transport', 'Marketplace', 'Community', 'Profile', 'Home']) {
      final tab = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      );
      expect(tab, findsOneWidget);
      await tester.tap(tab);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(tester.takeException(), isNull, reason: label);
    }
  });

  testWidgets(
    'native Explore routes to filtered Radar and returns from services',
    (tester) async {
      for (final (label, filter) in [
        ('Rides', 'carpool'),
        ('For sale', 'listing'),
        ('Food spots', 'food'),
      ]) {
        await page(tester, const ExplorePage());
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.widgetWithText(ActionChip, label));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(
          tester
              .widget<CampusRadarPage>(find.byType(CampusRadarPage))
              .initialFilter,
          filter,
        );
        expect(tester.takeException(), isNull);
      }
      for (final label in ['Solo ride', 'Carpool', 'Delivery', 'Marketplace']) {
        await page(tester, const ExplorePage());
        await tester.scrollUntilVisible(find.text(label), 180);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.ensureVisible(find.text(label));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text(label).hitTestable());
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        final back = find.byTooltip('Back');
        expect(back, findsWidgets, reason: label);
        await tester.tap(back.first);
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(find.byType(ExplorePage), findsOneWidget);
        expect(tester.takeException(), isNull, reason: label);
      }
    },
  );

  testWidgets(
    'native service pages render, scroll and retain recovery states',
    (tester) async {
      final pages = <String, Widget>{
        'Login': const LoginPage(),
        'Register': const RegisterPage(),
        'Driver application': const RegisterDriverPage(),
        'Marketplace': const MarketplacePage(),
        'Create listing': const AddListingPage(),
        'Edit listing': EditListingPage(listing: listing),
        'Listing detail': ListingDetailPage(listing: listing),
        'My listings': const MyListingsPage(),
        'Wishlist': const WishlistPage(),
        'Solo ride': const TransportPage(),
        'Carpool': const TransportPage(initialMode: 1),
        'Create carpool': const PostCarpoolRidePage(),
        'Edit carpool': EditCarpoolRidePage(ride: ride),
        'Carpool details': CarpoolRideDetailPage(rideId: ride.id),
        'Passengers': CarpoolSlotPassengersPage(rideId: ride.id),
        'Delivery': const DeliveryPage(),
        'Delivery details': DeliveryDetailPage(requestId: deliveryId),
        'Delivery status': DeliveryFindingRunnerPage(requestId: deliveryId),
        'Activity': const MyActivityPage(),
        'Driver hub': const DriverJobsPage(),
        'Earnings': const EarningsDetailPage(),
        'Notifications': const NotificationsPage(isDriver: true),
        'Community chats': const CommunityPage(),
        'Help': const ChatBotPage(isDriver: true),
        'People': const CampusPeoplePage(),
        'Private shares': const CampusPrivateSharesPage(),
      };
      for (final entry in pages.entries) {
        await page(tester, entry.value);
        expect(find.byType(Scaffold), findsWidgets, reason: entry.key);
        final scroll = find.byType(Scrollable);
        if (scroll.evaluate().isNotEmpty) {
          await tester.drag(scroll.first, const Offset(0, -300));
          await tester.pump(const Duration(milliseconds: 400));
        }
        expect(tester.takeException(), isNull, reason: entry.key);
        debugPrint('NATIVE_PAGE_PASS: ${entry.key}');
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 250));
    },
  );

  testWidgets('real solo and carpool lifecycles preserve seats and history', (
    tester,
  ) async {
    final solo = BookingService(client: rider);
    final drive = BookingService(client: driver);
    Future<String> book() => solo.createBooking(
      pickupName: 'QA public gate',
      pickupLat: 2.2213407,
      pickupLng: 102.4531015,
      destinationName: 'QA public cafe',
      destinationLat: 2.2248936,
      destinationLng: 102.4574279,
      distanceKm: 1,
      fare: 3,
      scheduledAt: DateTime.now(),
    );
    final cancelled = await book();
    await solo.cancelBooking(cancelled);
    final trip = await book();
    await drive.acceptBooking(trip);
    await drive.startTrip(trip);
    await drive.completeTrip(trip);
    expect(
      (await rider
          .from('transport_bookings')
          .select('status')
          .eq('id', trip)
          .single())['status'],
      'completed',
    );
    final carpools = CarpoolService(client: driver);
    final passenger = CarpoolService(client: rider);
    final id = await carpools.createRide(
      pickupName: 'QA public gate',
      pickupLat: 2.2213407,
      pickupLng: 102.4531015,
      destinationName: 'QA public cafe',
      destinationLat: 2.2248936,
      destinationLng: 102.4574279,
      departureAt: DateTime.now().add(const Duration(hours: 2)),
      totalSeats: 3,
      pricePerSeat: 2,
      notes: 'LOCAL EXPERIENCE QA',
    );
    await passenger.requestBooking(rideId: id, seats: 1);
    final booking = await rider
        .from('carpool_bookings')
        .select('id')
        .eq('ride_id', id)
        .single();
    expect((await carpools.getRide(id))!.seatsRemaining, 2);
    await passenger.cancelBooking(booking['id'] as String);
    expect((await carpools.getRide(id))!.seatsRemaining, 3);
    await passenger.requestBooking(rideId: id, seats: 1);
    await carpools.startRide(id);
    await carpools.completeRide(id);
    expect((await carpools.getRide(id))!.status, 'completed');
    final status = await rider
        .from('carpool_bookings')
        .select('status')
        .eq('ride_id', id)
        .eq('status', 'completed');
    expect(status, hasLength(1));
    debugPrint(
      'REAL_CYCLE_PASS: solo cancel/accept/start/complete; carpool join/leave/rejoin/start/complete',
    );
  });
}
