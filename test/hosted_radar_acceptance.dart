// Run only after the explicitly approved Radar deployment. Creates clearly
// labelled QA records through the real forms; cleans up only those records.
// Never creates orders, moves funds, sends messages or changes user policies.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/main.dart' as app;
import 'package:fyptest/pages/post_carpool_ride_page.dart';
import 'package:fyptest/pages/add_listing_page.dart';
import 'package:fyptest/pages/campus_radar_page.dart';
import 'package:fyptest/services/carpool_service.dart';
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/quick_login_config.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/app_overlay.dart';

import 'real_backend/acceptance.dart' show RealBackendBinding;

void main() {
  RealBackendBinding();
  final run = 'QA_DEPLOY_${DateTime.now().millisecondsSinceEpoch}';
  late SupabaseClient client;
  final rides = <String>[], listings = <String>[];
  setUpAll(() async {
    if (!const bool.fromEnvironment('KHIDMA_HOSTED_ACCEPTANCE_APPROVED')) {
      throw StateError('Explicitly authorized hosted acceptance required.');
    }
    await app.main();
    client = Supabase.instance.client;
    final account = QuickLoginConfig.accounts.first;
    if (!account.configured)
      throw StateError('Existing private QA login required.');
    await client.auth.signInWithPassword(
      email: account.email,
      password: account.password,
    );
    expect(await client.rpc('campus_radar_version'), 4);
    final profile = await client
        .from('profiles')
        .select('role')
        .eq('id', client.auth.currentUser!.id)
        .single();
    expect(profile['role'], 2);
  });
  tearDownAll(() async {
    for (final id in rides) {
      final row = await client
          .from('carpool_rides')
          .select('status')
          .eq('id', id)
          .maybeSingle();
      if (row?['status'] == 'open') await CarpoolService().cancelRide(id);
    }
    for (final id in listings) {
      await MarketplaceService().deleteListing(id);
    }
    debugPrint(
      'HOSTED_CLEANUP_PASS: only this run’s owned QA rides/listings cleaned; no orders or payments created',
    );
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
    fail('Timed out waiting for hosted data/UI.');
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

  bool hasMarker(WidgetTester tester, String id) =>
      find.byType(GoogleMap).evaluate().isNotEmpty &&
      tester
          .widget<GoogleMap>(find.byType(GoogleMap))
          .markers
          .any((m) => m.markerId.value == id);

  testWidgets(
    'hosted real Create Carpool appears on Radar then cancellation removes it',
    (tester) async {
      await page(tester, const PostCarpoolRidePage());
      await location(
        tester,
        'Destination',
        'Kedai Black UiTM Jasin',
        'Kedai Black UiTM Jasin',
      );
      await tester.enterText(
        field('Notes (optional)'),
        '$run — deployment verification',
      );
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
      final row = await client
          .from('carpool_rides')
          .select()
          .eq('notes', '$run — deployment verification')
          .single();
      final id = row['id'] as String;
      rides.add(id);
      expect(row['radar_destination_place_id'], isNull);
      expect(row['pickup_name'], 'UiTM Jasin main entrance');
      final publicRows = await CampusService().radar(2.20, 102.44, 2.24, 102.47);
      final publicRide = publicRows.singleWhere((r) => r['id'] == id);
      expect(publicRide['details']['destination'], isNot(row['destination_name']));
      await page(tester, const CampusRadarPage());
      await until(tester, () => hasMarker(tester, id));
      final marker = tester
          .widget<GoogleMap>(find.byType(GoogleMap))
          .markers
          .singleWhere((m) => m.markerId.value == id);
      expect(marker.position, const LatLng(2.2213407, 102.4531015));
      await CarpoolService().cancelRide(id);
      await until(tester, () => !hasMarker(tester, id));
      debugPrint(
        'HOSTED_CARPOOL_PASS: real form → hosted source → verified public map marker → cancellation refresh',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'hosted real Marketplace form appears on Radar then sold removes it',
    (tester) async {
      await page(tester, const AddListingPage());
      await tester.enterText(field('Item name'), '$run — QA only');
      await tester.enterText(field('Price (RM)'), '1');
      await tester.enterText(
        field('Description (optional)'),
        'Temporary deployment verification. Not for sale.',
      );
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
      final row = await client
          .from('marketplace_listings')
          .select('id')
          .eq('name', '$run — QA only')
          .single();
      final id = row['id'] as String;
      listings.add(id);
      await page(tester, const CampusRadarPage());
      await until(tester, () => hasMarker(tester, id));
      final marker = tester
          .widget<GoogleMap>(find.byType(GoogleMap))
          .markers
          .singleWhere((m) => m.markerId.value == id);
      expect(marker.position.latitude, closeTo(2.2248936, 0.00001));
      await MarketplaceService().markAsSold(id);
      await until(tester, () => !hasMarker(tester, id));
      debugPrint(
        'HOSTED_MARKETPLACE_PASS: real form → hosted listing → public meetup marker → sold refresh',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'hosted public food configuration and Radar privacy contract are active',
    (tester) async {
      final spots = await client
          .from('campus_food_spots')
          .select('place_id,name')
          .eq('active', true);
      expect(spots, hasLength(2));
      final rows = await CampusService().radar(2.20, 102.44, 2.24, 102.47);
      for (final row in rows) {
        expect(['carpool', 'listing', 'food'], contains(row['kind']));
        expect(row.containsKey('rider_id'), false);
        expect(row.containsKey('owner_id'), false);
        if (row['kind'] == 'food') {
          expect(row['resource_id'], isNull);
          expect(row['details']['completed_requests'], greaterThanOrEqualTo(3));
        }
      }
      debugPrint(
        'HOSTED_FOOD_PRIVACY_PASS: two verified venues; aggregate-only contract; no synthetic hosted food completions',
      );
    },
  );
}
