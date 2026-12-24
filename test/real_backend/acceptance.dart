// Real HTTP -> PostgREST -> restored PostgreSQL schema/RLS/migrations.
// No MockClient, prebuilt Radar rows, or injected invalidation events.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/post_carpool_ride_page.dart';
import 'package:fyptest/pages/add_listing_page.dart';
import 'package:fyptest/pages/edit_listing_page.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/pages/campus_radar_page.dart';
import 'package:fyptest/pages/delivery_request_page.dart';
import 'package:fyptest/services/delivery_service.dart';
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/services/radar_publication_service.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/app_overlay.dart';

import 'local_session.dart';

const gate = 'ChIJwz1oTZDC0TERoSa6ThYdayE';
const cafe = 'ChIJrS1F6wvD0TERhW2Z6WgEtyI';
const black = 'ChIJIySD2I3C0TEROJthvZBa7Wk';

class RealBackendBinding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  RealBackendBinding();
  final run = 'REAL_RADAR_${DateTime.now().millisecondsSinceEpoch}';
  late SupabaseClient driver;
  setUpAll(() async {
    await initializeLocalBackend();
    driver = Supabase.instance.client;
  });
  Future<void> until(
    WidgetTester tester,
    bool Function() ready, {
    int seconds = 35,
  }) async {
    for (var i = 0; i < seconds * 2; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (ready()) return;
    }
    fail('Timed out waiting for a real backend/UI condition.');
  }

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
    await tester.pump(const Duration(milliseconds: 500));
  }

  Finder field(String label) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label,
  );
  Future<void> location(
    WidgetTester tester,
    String label,
    String query,
    String result,
  ) async {
    final suggestion = find.byWidgetPredicate(
      (w) =>
          w is ListTile &&
          w.title is Text &&
          ((w.title as Text).data ?? '').contains(result),
    );
    await tester.ensureVisible(field(label));
    await tester.enterText(field(label), query);
    await until(tester, () => suggestion.evaluate().isNotEmpty);
    await tester.tap(suggestion.first);
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> publicPlace(
    WidgetTester tester,
    String label,
    String name,
  ) async {
    final dropdown = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<String> &&
          w.decoration.labelText == label,
    );
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
  }

  Future<void> mapShows(WidgetTester tester, String id) => until(
    tester,
    () =>
        find.byType(GoogleMap).evaluate().isNotEmpty &&
        tester
            .widget<GoogleMap>(find.byType(GoogleMap))
            .markers
            .any((m) => m.markerId.value == id),
  );
  testWidgets(
    'real carpool form creates a persisted ride that appears automatically on map',
    (tester) async {
      await page(tester, const PostCarpoolRidePage());
      await location(
        tester,
        'Destination',
        'Kedai Black UiTM Jasin',
        'Kedai Black UiTM Jasin',
      );
      await tester.enterText(field('Notes (optional)'), run);
      await publicPlace(
        tester,
        'Public pickup point',
        'UiTM Jasin main entrance',
      );
      await until(
        tester,
        () =>
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Post Ride'),
                )
                .onPressed !=
            null,
      );
      await tester.ensureVisible(find.text('Post Ride'));
      await tester.tap(find.text('Post Ride'));
      await until(
        tester,
        () => find.text('Ride published').evaluate().isNotEmpty,
      );
      final row = await driver
          .from('carpool_rides')
          .select()
          .eq('notes', run)
          .single();
      expect(row['radar_pickup_place_id'], gate);
      expect(row['radar_destination_place_id'], isNull);
      expect(row['pickup_name'], 'UiTM Jasin main entrance');
      final id = row['id'] as String;
      expect(
        await driver
            .from('campus_public_points')
            .select('id')
            .eq('resource_id', id),
        isEmpty,
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 500));
      // Open the unchanged real Radar page: initial read and 15-second fallback.
      await page(tester, const CampusRadarPage());
      await mapShows(tester, id);
      final marker = tester
          .widget<GoogleMap>(find.byType(GoogleMap))
          .markers
          .firstWhere((m) => m.markerId.value == id);
      expect(marker.position, const LatLng(2.2213407, 102.4531015));
      marker.onTap?.call();
      await tester.pump(const Duration(milliseconds: 500));
      await driver
          .from('carpool_rides')
          .update({'seats_remaining': 1})
          .eq('id', id);
      await until(
        tester,
        () => find
            .descendant(
              of: find.byKey(ValueKey('radar-result:$id')),
              matching: find.textContaining('1 seat left'),
            )
            .evaluate()
            .isNotEmpty,
        seconds: 22,
      );
      await driver
          .from('carpool_rides')
          .update({'seats_remaining': 0})
          .eq('id', id);
      await until(
        tester,
        () => !tester
            .widget<GoogleMap>(find.byType(GoogleMap))
            .markers
            .any((m) => m.markerId.value == id),
        seconds: 22,
      );
      await driver
          .from('carpool_rides')
          .update({'seats_remaining': 2})
          .eq('id', id);
      await mapShows(tester, id);
      await expectLater(
        RadarPublicationService().updatePoints('carpool', id, cafe),
        throwsStateError,
      );
      await driver
          .from('carpool_rides')
          .update({'seats_remaining': 3})
          .eq('id', id);
      await RadarPublicationService().updatePoints('carpool', id, cafe);
      final moved = await driver
          .from('carpool_rides')
          .select()
          .eq('id', id)
          .single();
      expect(moved['pickup_name'], 'Kafetaria UiTM Jasin');
      expect(moved['pickup_lat'], closeTo(2.2248936, 0.00001));
      expect(moved['radar_destination_place_id'], isNull);
      await until(
        tester,
        () => tester
            .widget<GoogleMap>(find.byType(GoogleMap))
            .markers
            .any(
              (m) =>
                  m.markerId.value == id &&
                  (m.position.latitude - 2.2248936).abs() < 0.00001,
            ),
        seconds: 22,
      );
      await RadarPublicationService().updatePoints('carpool', id, gate);
      debugPrint(
        'REAL_BACKEND_PASS carpool=$id persisted; automatic map marker and source refresh verified',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 750));
    },
  );
  testWidgets(
    'real Marketplace form publishes an active listing and removes sold marker',
    (tester) async {
      await page(tester, const AddListingPage());
      await tester.enterText(field('Item name'), '$run Book');
      await tester.enterText(field('Price (RM)'), '12');
      await publicPlace(
        tester,
        'Public meetup for Radar',
        'Kafetaria UiTM Jasin',
      );
      await tester.ensureVisible(find.text('Post listing'));
      await tester.tap(find.text('Post listing'));
      await until(
        tester,
        () => find.text('Listing published').evaluate().isNotEmpty,
      );
      final row = await driver
          .from('marketplace_listings')
          .select()
          .eq('name', '$run Book')
          .single();
      final id = row['id'] as String;
      expect(row['radar_meetup_place_id'], cafe);
      // Change the deal method in the real edit form and choose a validated
      // pickup, rather than relying on coordinates from the original listing.
      await page(
        tester,
        EditListingPage(listing: MarketplaceListing.fromMap(row)),
      );
      await tester.ensureVisible(find.text('Delivery (Khidma)'));
      await tester.tap(find.text('Delivery (Khidma)'));
      await tester.pump(const Duration(milliseconds: 500));
      await location(
        tester,
        'Pickup location',
        'Kafetaria UiTM Jasin',
        'Kafetaria UiTM Jasin',
      );
      await tester.ensureVisible(find.text('Save Changes'));
      await tester.tap(find.text('Save Changes'));
      await until(
        tester,
        () => find.text('Listing updated').evaluate().isNotEmpty,
      );
      final edited = await driver
          .from('marketplace_listings')
          .select()
          .eq('id', id)
          .single();
      expect(edited['deal_method'], 'delivery');
      expect(edited['pickup_lat'], closeTo(2.2248936, 0.0001));
      expect(edited['radar_meetup_place_id'], cafe);
      await page(tester, const CampusRadarPage());
      await mapShows(tester, id);
      final data = await CampusService().radar(2.20, 102.44, 2.24, 102.47);
      final listing = data.singleWhere((r) => r['resource_id'] == id);
      expect(listing['details']['meetup'], 'Kafetaria UiTM Jasin');
      expect(listing['details']['price'], 12);
      await MarketplaceService().markAsSold(id);
      await until(
        tester,
        () => !tester
            .widget<GoogleMap>(find.byType(GoogleMap))
            .markers
            .any((m) => m.markerId.value == id),
        seconds: 22,
      );
      await driver
          .from('marketplace_listings')
          .update({'status': 'available'})
          .eq('id', id);
      await mapShows(tester, id);
      debugPrint(
        'REAL_BACKEND_PASS listing=$id persisted; automatic map marker and sold removal verified',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 750));
    },
  );
  testWidgets(
    'real food booking and completed deliveries generate only anonymous public food marker',
    (tester) async {
      final before = await CampusService().radar(2.20, 102.44, 2.24, 102.47);
      final previous = before.where((r) => r['kind'] == 'food').toList();
      final completedBefore = previous.isEmpty
          ? 0
          : (previous.first['details']['completed_requests'] as num).toInt();
      final customer = await localClient('2');
      await signInLocalAccount(driver, '2');
      await page(
        tester,
        const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: DeliveryRequestPage(),
          ),
        ),
      );
      await tester.enterText(field('Food items'), 'Chicken rice');
      await tester.enterText(
        field('Additional instructions (optional)'),
        '$run PRIVATE_INSTRUCTIONS',
      );
      await tester.enterText(field('Maximum item budget'), '10');
      await location(
        tester,
        'Pickup location',
        'Kafetaria UiTM Jasin',
        'Kafetaria UiTM Jasin',
      );
      await location(
        tester,
        'Drop-off location',
        'UiTM Jasin',
        'Kampus Jasin',
      );
      await until(
        tester,
        () => find.text('SEND REQUEST').evaluate().isNotEmpty,
      );
      await tester.ensureVisible(find.text('SEND REQUEST'));
      await tester.tap(find.text('SEND REQUEST'));
      await until(
        tester,
        () => find.text('Finding runner...').evaluate().isNotEmpty,
      );
      final first = await customer
          .from('delivery_requests')
          .select()
          .eq('instructions', '$run PRIVATE_INSTRUCTIONS')
          .single();
      expect(first['food_items'], ['Chicken rice']);
      expect(first['public_food_spot_id'], isNotNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 750));
      await signInLocalAccount(driver, '1');
      final runner = DeliveryService(client: driver);
      Future<void> complete(String id) async {
        await runner.acceptRequest(id);
        await runner.submitPurchase(
          id,
          itemCost: 5,
          receiptUrl: '$localApiUrl/qa-receipt',
        );
        await runner.startDelivery(id, 'food');
        await runner.completeDelivery(id);
      }

      await complete(first['id']);
      for (final account in ['3', '4']) {
        final client = await localClient(account);
        final id = await DeliveryService(client: client).createRequest(
          pickupName: 'Kafetaria UiTM Jasin',
          pickupLat: 2.2248936,
          pickupLng: 102.4574279,
          destinationName: 'PRIVATE_DESTINATION_$run',
          destinationLat: 2.226,
          destinationLng: 102.456,
          category: 'food',
          instructions: '$run PRIVATE_INSTRUCTIONS',
          distanceKm: 1,
          fare: 5,
          itemBudget: 10,
          pickupScope: 'inside',
          pickupPlaceId: cafe,
          foodItems: ['Chicken rice'],
        );
        await complete(id);
        await client.dispose();
      }
      final food = await driver
          .from('campus_food_spots')
          .select('id')
          .eq('place_id', cafe)
          .single();
      await page(tester, const CampusRadarPage());
      await mapShows(tester, food['id']);
      final rows = await CampusService().radar(2.20, 102.44, 2.24, 102.47);
      final spot = rows.singleWhere(
        (r) => r['kind'] == 'food' && r['id'] == food['id'],
      );
      expect(spot['resource_id'], isNull);
      expect(spot['details']['completed_requests'], completedBefore + 3);
      expect(jsonEncode(rows), isNot(contains('PRIVATE_')));
      expect(jsonEncode(spot), isNot(contains(first['id'])));
      debugPrint(
        'REAL_BACKEND_PASS foodSpot=${food['id']} derived from completed persisted requests by 3 distinct accounts; privacy verified',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 750));
      await customer.dispose();
    },
  );
}
