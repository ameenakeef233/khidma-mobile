import 'package:fyptest/widgets/app_mode_host.dart';
import 'package:fyptest/pages/profile_listings_page.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/pages/profilepage.dart';
import 'package:fyptest/pages/public_profile_page.dart';
import 'package:fyptest/pages/listing_detail_page.dart';
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/widgets/profile_listings.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/marketplace_listing_card.dart';

import 'carpool_service_test.dart' show clientFor;
import 'community_profiles_test.dart' show ProfileCampus;
import 'profile_marketplace_polish_test.dart'
    show initializePolishBackend, polishWidgets;

Map<String, dynamic> item(String id, String seller, String status) => {
  'id': id,
  'seller_id': seller,
  'name': 'Campus $id',
  'price': 20,
  'status': status,
  'created_at': '2026-12-01T10:00:00Z',
};

class Inventory implements MarketplaceService {
  bool fail = false;
  int extra = 0;
  final owners = <String>[];
  final changes = StreamController<void>.broadcast();
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  Stream<List<MarketplaceListing>> watchSellerListings(String sellerId) async* {
    owners.add(sellerId);
    if (fail) throw StateError('Offline');
    List<MarketplaceListing> rows() => [
      MarketplaceListing.fromMap(item('lamp', sellerId, 'available')),
      MarketplaceListing.fromMap(item('book', sellerId, 'sold')),
      for (var i = 0; i < extra; i++)
        MarketplaceListing.fromMap(item('extra-$i', sellerId, 'available')),
      MarketplaceListing.fromMap(item('hidden', sellerId, 'draft')),
      MarketplaceListing.fromMap(
        item('someone-else', 'unrelated', 'available'),
      ),
    ];
    yield rows();
    yield* changes.stream.map((_) => rows());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initializePolishBackend);
  tearDownAll(() => Supabase.instance.dispose());

  test(
    'seller inventory reads only the requested seller and public statuses',
    () async {
      final calls = <http.Request>[];
      final client = await clientFor((request) async {
        calls.add(request);
        return http.Response(
          jsonEncode([item('lamp', 'seller', 'sold')]),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final rows = await MarketplaceService(client: client)
          .watchSellerListings('seller')
          .first;
      expect(rows.single.status, 'sold');
      expect(calls.single.url.queryParameters['seller_id'], 'eq.seller');
      expect(
        calls.single.url.queryParameters['status']!.replaceAll('"', ''),
        'in.(available,sold)',
      );
      expect(calls.single.method, 'GET');
    },
  );

  for (final own in [true, false]) {
    polishWidgets(
      '${own ? 'Own' : 'Public'} profile shows both statuses and opens listing details',
      (tester) async {
        final inventory = Inventory();
        addTearDown(inventory.changes.close);
        await tester.pumpWidget(
          MaterialApp(
            theme: KhidmaTheme.light(),
            home: own
                ? ProfilePage(marketplaceService: inventory)
                : PublicProfilePage(
                    userId: 'seller',
                    service: ProfileCampus(),
                    marketplaceService: inventory,
                  ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pumpAndSettle();
        expect(inventory.owners, [own ? 'qa-rider' : 'seller']);
        if (own) {
          expect(
            tester.getTopLeft(find.byType(AccountModeCard)).dy,
            lessThan(tester.getTopLeft(find.byType(ProfileListings)).dy),
          );
        }
        expect(find.text('View all (2)'), findsOneWidget);
        expect(find.byKey(const ValueKey('listing-filter-all')), findsNothing);
        await tester.ensureVisible(find.text('View all (2)'));
        await tester.tap(find.text('View all (2)'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ProfileListingsPage>(find.byType(ProfileListingsPage))
              .userId,
          own ? 'qa-rider' : 'seller',
        );
        expect(
          find.byKey(const ValueKey('listing-filter-all')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('listing-filter-available')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('listing-filter-sold')),
          findsOneWidget,
        );
        expect(find.byType(MarketplaceListingCard), findsNWidgets(2));
        await tester.ensureVisible(
          find.byKey(const ValueKey('listing-filter-sold')),
        );
        await tester.tap(find.byKey(const ValueKey('listing-filter-sold')));
        await tester.pumpAndSettle();
        expect(find.byType(MarketplaceListingCard), findsOneWidget);
        expect(
          tester
              .widget<MarketplaceListingCard>(
                find.byType(MarketplaceListingCard),
              )
              .listing
              .status,
          'sold',
        );
        await tester.ensureVisible(find.text('Campus book'));
        await tester.tap(find.text('Campus book'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ListingDetailPage>(find.byType(ListingDetailPage))
              .listing
              .id,
          'book',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  polishWidgets(
    'inventory filters fit small screens with enlarged text and retry recovers',
    (tester) async {
      final inventory = Inventory()..fail = true;
      addTearDown(inventory.changes.close);
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.8)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: ProfileListings(
                  userId: 'seller',
                  service: inventory,
                  preview: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Could not load listings. Retry'), findsOneWidget);
      inventory.fail = false;
      await tester.tap(find.text('Could not load listings. Retry'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('listing-filter-available')),
      );
      await tester.tap(find.byKey(const ValueKey('listing-filter-available')));
      await tester.pumpAndSettle();
      expect(find.byType(MarketplaceListingCard), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  for (final large in [false, true]) {
    polishWidgets(
      'preview is capped at six and an intentional pull opens only this seller inventory: large=$large',
      (tester) async {
        final inventory = Inventory()..extra = 8;
        addTearDown(inventory.changes.close);
        if (large) {
          tester.view.physicalSize = const Size(320, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
        }
        await tester.pumpWidget(
          MaterialApp(
            theme: KhidmaTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(large ? 1.8 : 1)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: ProfileListings(userId: 'seller', service: inventory),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'preview layout');
        final carousel = find.byKey(
          const ValueKey('profile-listings-carousel-seller'),
        );
        final list = tester.widget<ListView>(carousel);
        expect(
          tester.getSize(carousel).height,
          lessThanOrEqualTo(large ? 280 : 205),
        );
        final firstCard = find
            .descendant(
              of: carousel,
              matching: find.byType(MarketplaceListingCard),
            )
            .first;
        expect(tester.getSize(firstCard).width, lessThanOrEqualTo(148));
        expect(
          (list.childrenDelegate as SliverChildBuilderDelegate).childCount,
          13,
        ); // Six cards, six gaps, end tile.
        final scroll = tester.state<ScrollableState>(
          find
              .descendant(of: carousel, matching: find.byType(Scrollable))
              .first,
        );
        scroll.position.jumpTo(scroll.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'end tile layout');
        expect(find.byType(ProfileListingsPage), findsNothing);
        expect(find.text('Pull to see all'), findsOneWidget);
        await tester.drag(carousel, const Offset(-200, 0));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ProfileListingsPage>(find.byType(ProfileListingsPage))
              .userId,
          'seller',
        );
        expect(
          find.byKey(const ValueKey('listing-filter-all')),
          findsOneWidget,
        );
        final all = tester
            .widgetList<MarketplaceListingCard>(
              find.byType(MarketplaceListingCard),
            )
            .map((w) => w.listing)
            .toList();
        expect(all, hasLength(10));
        expect(all.every((item) => item.sellerId == 'seller'), isTrue);
        expect(tester.takeException(), isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(ProfileListingsPage), findsNothing);
      },
    );
  }
}
