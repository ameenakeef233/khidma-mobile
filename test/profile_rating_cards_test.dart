import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/pages/carpool_page.dart';
import 'package:fyptest/pages/community_page.dart';
import 'package:fyptest/pages/social_page.dart';
import 'package:fyptest/models/shared_resource.dart';
import 'package:fyptest/widgets/attention_badge.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/marketplace_listing_card.dart';
import 'package:fyptest/widgets/rated_profile_name.dart';

import 'community_polish_test.dart' show CommunityFixture;
import 'social_reputation_test.dart' show SocialFixture;

const reputation = <String, dynamic>{
  'name': 'Aina',
  'rating': 4.8,
  'review_count': 20,
};

class CircleFixture extends CommunityFixture {
  @override
  Future<Map<String, dynamic>> circle(String id) async => {
    'name': 'Campus friends',
    'owner_id': 'me',
    'description': 'A place to plan our next campus trip.',
    'image_url': null,
    'members': [
      {'user_id': 'me', 'role': 'admin'},
      {'user_id': 'friend', 'role': 'member'},
    ],
    'plans': [],
    'invites': [],
  };
  @override
  Future<Map<String, dynamic>?> preview(SharedResource r) async => {
    'title': r.id == 'me' ? 'Amir' : 'Aina',
  };
}

void main() {
  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    bool narrow = false,
  }) async {
    if (narrow) {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(narrow ? 1.8 : 1)),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final narrow in [false, true]) {
    testWidgets(
      'seller identity opens profile separately from product ($narrow)',
      (tester) async {
        var profiles = 0, products = 0;
        final listing = MarketplaceListing(
          id: 'listing',
          sellerId: 'seller',
          condition: 'like_new',
          name: 'Campus textbook',
          price: 20,
          status: 'available',
          dealMethod: 'meetup',
          createdAt: DateTime(2026),
          sellerReputation: reputation,
        );
        await mount(
          tester,
          Center(
            child: SizedBox(
              width: 180,
              height: narrow ? 520 : 360,
              child: MarketplaceListingCard(
                listing: listing,
                showLike: false,
                onTap: () => products++,
                onProfile: (id) {
                  expect(id, 'seller');
                  profiles++;
                },
              ),
            ),
          ),
          narrow: narrow,
        );
        expect(find.text('4.8'), findsNothing);
        expect(find.text('No reviews yet'), findsNothing);
        expect(find.textContaining('Like new · '), findsOneWidget);
        expect(find.textContaining('ago'), findsOneWidget);
        expect(find.text('Aina'), findsOneWidget);
        await tester.tap(find.text('Aina'));
        await tester.pumpAndSettle();
        expect(profiles, 1);
        expect(products, 0);
        await tester.tap(find.text('Campus textbook'));
        expect(products, 1);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets('driver rating opens profile separately from ride ($narrow)', (
      tester,
    ) async {
      var profiles = 0, rides = 0;
      final ride = CarpoolRide(
        id: 'ride',
        driverId: 'driver',
        pickupName: 'Campus',
        pickupLat: 2,
        pickupLng: 102,
        destinationName: 'Town',
        departureAt: DateTime(2026, 12, 20, 10),
        totalSeats: 3,
        seatsRemaining: 2,
        pricePerSeat: 5,
        status: 'open',
        createdAt: DateTime(2026),
        driverReputation: reputation,
      );
      await mount(
        tester,
        ListView(
          children: [
            CarpoolDiscoveryCard(
              ride: ride,
              onTap: () => rides++,
              onProfile: (id) {
                expect(id, 'driver');
                profiles++;
              },
            ),
          ],
        ),
        narrow: narrow,
      );
      expect(find.text('4.8'), findsOneWidget);
      await tester.tap(find.text('Aina'));
      await tester.pumpAndSettle();
      expect(profiles, 1);
      expect(rides, 0);
      await tester.ensureVisible(find.text('Review ride'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review ride'));
      expect(rides, 1);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('unreviewed profile clearly states it has no reviews', (
    tester,
  ) async {
    await mount(
      tester,
      const RatedProfileName(
        userId: 'new',
        role: 'driver',
        name: 'New driver',
        reputation: {'rating': null, 'review_count': 0},
      ),
    );
    expect(find.text('No reviews yet'), findsOneWidget);
    expect(find.text('0.0'), findsNothing);
  });
  testWidgets('optional reviews do not add attention or appear on Following', (
    tester,
  ) async {
    final s = SocialFixture();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await s.updates.events.close();
    });
    await mount(tester, ListView(children: [SocialNetworkCard(service: s)]));
    expect(find.textContaining('pending'), findsNothing);
    expect(find.byType(AttentionBadge), findsNothing);
    await tester.tap(find.text('Following & reviews'));
    await tester.pumpAndSettle();
    expect(find.text('Rate & give feedback'), findsNothing);
    await tester.tap(find.text('Reviews'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Reviews are optional'), findsOneWidget);
    expect(find.textContaining('pending'), findsNothing);
    await tester.ensureVisible(find.text('Rate & give feedback'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rate & give feedback'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Not now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(s.reviews, isEmpty);
  });
  testWidgets('Circle controls remain available in the new narrow layout', (
    tester,
  ) async {
    final s = CircleFixture();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await s.changes.close();
    });
    await mount(tester, CirclePage(id: 'circle', service: s), narrow: true);
    expect(find.text('Campus friends'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Manage Circle'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage Circle'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Edit Circle'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Edit Circle'), findsOneWidget);
    expect(s.actions, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
