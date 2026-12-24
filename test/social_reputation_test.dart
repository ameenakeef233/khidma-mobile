import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/models/selected_location.dart';
import 'package:fyptest/pages/social_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/destination_carpool_service.dart';
import 'package:fyptest/services/social_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/transaction_review.dart';

class SocialUpdates implements CampusService {
  final events = StreamController<void>.broadcast();
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  void notifyChanges() => events.add(null);
  @override
  Stream<T> watch<T>(Future<T> Function() query) async* {
    yield await query();
    yield* events.stream.asyncMap((_) => query());
  }
}

class SocialFixture implements SocialService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  final SocialUpdates updates = SocialUpdates();
  @override
  String get userId => 'me';
  bool following = false,
      failReview = false,
      reviewed = false,
      received = false;
  final reviews = <List<Object>>[];
  final followActions = <bool>[];
  final transaction = <String, dynamic>{
    'id': 'driver',
    'name': 'Aina',
    'role': 'driver',
    'kind': 'transport',
    'source_id': 'trip',
    'title': 'Campus → Town',
    'review': null,
  };
  @override
  Future<Map<String, dynamic>?> reviewContext(
    String kind,
    String source,
  ) async => {
    ...transaction,
    'review': reviewed ? {'stars': 4, 'feedback': 'On time'} : null,
  };
  @override
  Future<void> review(
    String kind,
    String source,
    int stars,
    String feedback,
  ) async {
    if (failReview) throw StateError('offline');
    reviews.add([kind, source, stars, feedback]);
    reviewed = true;
    updates.notifyChanges();
  }

  @override
  Future<void> follow(String id, bool value) async {
    followActions.add(value);
    following = value;
    updates.notifyChanges();
  }

  @override
  Future<void> confirmReceipt(String id) async {
    received = true;
    updates.notifyChanges();
  }

  @override
  Future<Map<String, dynamic>> people({
    String search = '',
    String scope = 'all',
    String? owner,
    int offset = 0,
  }) async => {
    'people': [
      {
        'id': 'driver',
        'name': 'Aina',
        'role': 'Driver',
        'rating': 4.8,
        'review_count': 20,
        'is_following': following,
      },
    ],
    'has_more': false,
  };
  @override
  Future<Map<String, dynamic>> reviewDashboard() => dashboard();
  @override
  Future<Map<String, dynamic>> dashboard() async => {
    'me': {
      'reputation': {'rating': null, 'review_count': 0},
      'followers': 3,
      'following': following ? 1 : 0,
    },
    'pending_count': reviewed ? 0 : 1,
    'pending': reviewed ? [] : [transaction],
    'receipts': received
        ? []
        : [
            {'id': 'order', 'title': 'Textbook'},
          ],
    'activity': following
        ? [
            {
              'kind': 'listing',
              'id': 'listing',
              'user_id': 'driver',
              'name': 'Aina',
              'title': 'Notebook',
              'price': 5,
              'reputation': {'name': 'Aina', 'rating': 4.8, 'review_count': 20},
            },
          ]
        : [],
  };
  @override
  Future<Map<String, dynamic>?> profile(String id, {int offset = 0}) async => {
    'id': id,
    'reputation': {'rating': 4.8, 'review_count': 20},
    'followers': 3,
    'following': 1,
    'is_following': following,
    'roles': [
      {'role': 'driver', 'rating': 4.8, 'review_count': 20},
    ],
    'reviews': [
      {
        'stars': 5,
        'feedback': 'Friendly and punctual',
        'subject_role': 'driver',
        'created_at': '2026-12-14T01:00:00Z',
        'reviewer_id': 'peer',
        'reviewer_name': 'Amir',
      },
    ],
  };
}

void main() {
  Future<SocialFixture> mount(
    WidgetTester tester,
    Widget Function(SocialFixture) builder, {
    bool narrow = false,
  }) async {
    final s = SocialFixture();
    if (narrow) {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await s.updates.events.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(narrow ? 1.8 : 1)),
          child: child!,
        ),
        home: builder(s),
      ),
    );
    await tester.pumpAndSettle();
    return s;
  }

  testWidgets(
    'review requires stars, keeps feedback on failure and submits the source once',
    (tester) async {
      final s = await mount(
        tester,
        (s) => Scaffold(
          body: TransactionReviewCard(
            kind: 'transport',
            sourceId: 'trip',
            service: s,
          ),
        ),
      );
      await tester.tap(find.text('Rate & give feedback'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Submit review'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('4 stars'));
      await tester.enterText(find.byType(TextField), 'On time');
      s.failReview = true;
      await tester.ensureVisible(find.text('Submit review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit review'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Your feedback is kept'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'On time',
      );
      expect(s.reviews, isEmpty);
      s.failReview = false;
      await tester.ensureVisible(find.text('Submit review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit review'));
      await tester.pumpAndSettle();
      expect(s.reviews, [
        ['transport', 'trip', 4, 'On time'],
      ]);
      expect(find.text('Your review'), findsOneWidget);
      expect(find.text('Rate & give feedback'), findsNothing);
    },
  );
  testWidgets('follow and unfollow refresh the real state and counts', (
    tester,
  ) async {
    final s = await mount(tester, (s) => SocialPeoplePage(service: s));
    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(s.followActions, [true]);
    expect(find.text('Following'), findsOneWidget);
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(s.followActions, [true, false]);
    expect(find.text('Follow'), findsOneWidget);
  });
  testWidgets('purchase completion requires explicit buyer confirmation', (
    tester,
  ) async {
    final s = await mount(tester, (s) => SocialPage(service: s));
    expect(find.text('Rate & give feedback'), findsOneWidget);
    await tester.tap(find.text('Received a purchase?'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('I received this item'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I received this item'));
    await tester.pumpAndSettle();
    expect(s.received, isFalse);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(s.received, isFalse);
    await tester.tap(find.text('I received this item'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(s.received, isTrue);
    expect(find.text('I received this item'), findsNothing);
  });
  testWidgets(
    'profile reviews and network controls fit large text on small screens',
    (tester) async {
      await mount(
        tester,
        (s) => Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [SocialProfilePanel(userId: 'driver', service: s)],
          ),
        ),
        narrow: true,
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(
        find.text('Reviews from completed transactions'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reviews from completed transactions'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Friendly and punctual'), 150);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('following feed and review form fit large text', (tester) async {
    final s = await mount(tester, (s) => SocialPage(service: s), narrow: true);
    s.following = true;
    s.updates.notifyChanges();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('About you'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Rate & give feedback'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Rate & give feedback'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rate & give feedback'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('5 stars'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'reviews page separates unreviewed transactions from received feedback',
    (tester) async {
      final s = await mount(
        tester,
        (s) => SocialPage(service: s),
        narrow: true,
      );
      expect(find.text('Following'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Rate & give feedback'), 180,
      scrollable: find.byType(Scrollable).first,
    );
      expect(find.text('Rate & give feedback'), findsOneWidget);
      await tester.tap(find.text('About you'));
      await tester.pumpAndSettle();
      expect(find.text('Friendly and punctual'), findsOneWidget);
      expect(find.text('Rate & give feedback'), findsNothing);
      expect(find.text('Campus → Town'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('To review').first);
      await tester.pumpAndSettle();
      s.reviewed = true;
      s.updates.notifyChanges();
      await tester.pumpAndSettle();
      expect(find.text('Rate & give feedback'), findsNothing);
    },
  );
  test('destination matching keeps location eligibility before reputation', () {
    final now = DateTime(2026, 12, 14);
    CarpoolRide ride(String id, double lat, double score) => CarpoolRide(
      id: id,
      driverId: id,
      pickupName: 'Campus',
      pickupLat: 2,
      pickupLng: 102,
      destinationName: 'Town',
      destinationLat: lat,
      destinationLng: 102,
      departureAt: now.add(const Duration(hours: 1)),
      totalSeats: 3,
      seatsRemaining: 2,
      pricePerSeat: 5,
      status: 'open',
      createdAt: now,
      driverReputation: {'score': score, 'review_count': 10},
    );
    final results = rankDestinationCarpools(
      [ride('outside', 3, 5), ride('lower', 2, 4), ride('higher', 2, 4.8)],
      const SelectedLocation(
        placeId: 'town',
        address: 'Town',
        name: 'Town',
        latitude: 2,
        longitude: 102,
      ),
      now: now,
    );
    expect(results.map((r) => r.ride.id), ['higher', 'lower']);
    expect(
      compareReputation(
        {'score': 4.6, 'review_count': 50},
        {'score': 4.16, 'review_count': 1},
      ),
      lessThan(0),
    );
    expect(
      compareReputation(
        {
          'score': 4.5,
          'review_count': 10,
          'is_following': true,
          'followers': 3,
        },
        {'score': 4.5, 'review_count': 10, 'followers': 100},
      ),
      lessThan(0),
    );
    expect(
      compareReputation(
        {'score': 4.5, 'review_count': 10, 'followers': 12},
        {'score': 4.5, 'review_count': 10, 'followers': 2},
      ),
      lessThan(0),
    );
  });
}
