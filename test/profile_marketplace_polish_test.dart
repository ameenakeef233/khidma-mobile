import 'package:fyptest/widgets/app_banner_host.dart';
import 'package:fyptest/models/notification.dart';
import 'package:fyptest/pages/marketplace_order_detail_page.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/models/marketplace_order.dart';
import 'package:fyptest/pages/marketplace_chat_page.dart';
import 'package:fyptest/pages/add_listing_page.dart';
import 'package:fyptest/pages/edit_listing_page.dart';
import 'package:fyptest/pages/listing_detail_page.dart';
import 'package:fyptest/pages/marketplacepage.dart';
import 'package:fyptest/pages/my_activity_page.dart';
import 'package:fyptest/pages/my_listings_page.dart';
import 'package:fyptest/pages/profilepage.dart';
import 'package:fyptest/pages/wishlist_page.dart';
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/services/profile_service.dart';
import 'package:fyptest/widgets/campus_ui.dart';
import 'package:fyptest/widgets/app_mode_host.dart';
import 'package:fyptest/widgets/app_overlay.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/marketplace_listing_card.dart';

import 'social_reputation_test.dart' show SocialFixture;

final marketItems = [
  for (final (id, name, price, category) in [
    ('book', 'Campus textbook', 12.0, 'books'),
    ('lamp', 'Study lamp', 8.0, 'electronics'),
    ('sold', 'Old backpack', 5.0, 'fashion'),
  ])
    MarketplaceListing(
      id: id,
      sellerId: 'seller',
      name: name,
      price: price,
      category: category,
      description: 'Well cared for and ready for a new home.',
      location: 'UiTM Jasin',
      status: id == 'sold' ? 'sold' : 'available',
      dealMethod: 'meetup',
      meetupInfo: 'Library entrance',
      createdAt: DateTime(2026, 12, 14),
      sellerReputation: const {
        'name': 'Aina',
        'rating': 4.8,
        'review_count': 20,
        'score': 4.5,
      },
    ),
];

class MarketFixture implements MarketplaceService {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
  final events = StreamController<void>.broadcast();
  bool failWishlist = false;
  int deletes = 0;
  @override
  Stream<List<MarketplaceListing>> watchListings() async* {
    yield marketItems;
    yield* events.stream.map((_) => marketItems);
  }

  @override
  Stream<List<MarketplaceListing>> watchMyListings() => watchListings();
  @override
  Stream<MarketplaceListing?> watchListing(String id) async* {
    yield marketItems.firstWhere((i) => i.id == id);
    yield* events.stream.map((_) => marketItems.firstWhere((i) => i.id == id));
  }

  @override
  Future<MarketplaceListing?> getListing(String id) async =>
      marketItems.firstWhere((i) => i.id == id);
  @override
  Future<List<MarketplaceListing>> getMyWishlist() async {
    if (failWishlist) throw StateError('offline');
    return marketItems;
  }

  @override
  Stream<List<Map<String, dynamic>>> watchMySalesRaw() async* {
    yield orders;
    yield* events.stream.map((_) => orders);
  }

  @override
  Stream<List<Map<String, dynamic>>> watchMyPurchasesRaw() => watchMySalesRaw();
  List<Map<String, dynamic>> get orders => [
    {
      'id': 'order',
      'listing_id': 'book',
      'buyer_id': 'qa-rider',
      'seller_id': 'seller',
      'amount': 12,
      'status': 'paid',
      'payment_status': 'paid',
      'deal_method': 'meetup',
      'created_at': '2026-12-14T01:00:00Z',
    },
  ];
  @override
  Future<void> deleteListing(String id) async {
    deletes++;
  }
}

class OwnSocialFixture extends SocialFixture {
  @override
  String get userId => 'qa-rider';
}

void polishWidgets(String name, WidgetTesterCallback body) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      AppOverlay.hideAlert();
      AppOverlay.hideLoading();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 12));
      await tester.runAsync(() async {
        await Supabase.instance.client.removeAllChannels();
        await Supabase.instance.client.realtime.disconnect();
      });
      await tester.pump(const Duration(seconds: 12));
    }
  });
}

Future<void> initializePolishBackend({
  RealtimeClientOptions? realtimeOptions,
}) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/shared_preferences'),
        (call) async => call.method == 'getAll' ? <String, Object>{} : true,
      );
  await Supabase.initialize(
    url: 'https://qa.invalid',
    publishableKey: 'test-key',
    realtimeClientOptions:
        realtimeOptions ??
        const RealtimeClientOptions(
          disconnectOnEmptyChannelsAfter: Duration.zero,
          connectionCloseTimeout: Duration(milliseconds: 1),
        ),
    httpClient: MockClient((r) async {
      Object? data = <Object>[];
      if (r.url.path.endsWith('/profiles'))
        data = {
          'name': 'Amir',
          'email': 'amir@example.invalid',
          'avatar_url': null,
          'role': 1,
          'is_active': false,
        };
      if (r.url.path.endsWith('/social_rank')) {
        final ids = (jsonDecode(r.body) as Map)['p_users'] as List;
        data = {
          for (final id in ids)
            id: {'name': 'Aina', 'rating': 4.8, 'review_count': 20},
        };
      }
      if (r.url.path.endsWith('/social_attention_count')) data = 0;
      if (r.url.path.endsWith('/social_review_context')) data = null;
      return http.Response(
        jsonEncode(data),
        200,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    }),
    authOptions: const FlutterAuthClientOptions(
      autoRefreshToken: false,
      detectSessionInUri: false,
      localStorage: EmptyLocalStorage(),
    ),
  );
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'exp': 4102444800, 'sub': 'qa-rider'})))
      .replaceAll('=', '');
  await Supabase.instance.client.auth.recoverSession(
    jsonEncode({
      'access_token': 'e30.$payload.synthetic',
      'refresh_token': 'synthetic',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': 'qa-rider',
        'app_metadata': {},
        'user_metadata': {'khidma_mode': 'normal'},
        'aud': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
      },
    }),
  );
}

class DeliveryListingFixture extends MarketFixture {
  DeliveryListingFixture(this.listing);
  final MarketplaceListing listing;
  @override
  Stream<MarketplaceListing?> watchListing(String id) => Stream.value(listing);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initializePolishBackend);
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
  }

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
    addTearDown(() async {
      AppOverlay.hideAlert();
      AppOverlay.hideLoading();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 12));
      await tester.runAsync(() async {
        await Supabase.instance.client.removeAllChannels();
        await Supabase.instance.client.realtime.disconnect();
      });
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        navigatorKey: appNavigatorKey,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(narrow ? 1.8 : 1)),
          child: child!,
        ),
        home: child,
      ),
    );
    await settle(tester);
  }

  Future<void> reveal(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(
      find.text(text),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
  }

  polishWidgets(
    'own profile combines identity and follower lists without extra reputation cards',
    (tester) async {
      final social = OwnSocialFixture();
      addTearDown(social.updates.events.close);
      await mount(tester, ProfilePage(socialService: social));
      expect(find.text('Amir'), findsOneWidget);
      await reveal(tester, 'Followers');
      expect(find.text('Your reputation'), findsNothing);
      expect(find.text('Recent feedback'), findsNothing);
      expect(find.byTooltip('Edit profile'), findsOneWidget);
      expect(find.byType(AccountModeButton), findsNothing);
      await tester.tap(find.text('Followers'));
      await settle(tester);
      expect(find.text('Aina'), findsOneWidget);
      Navigator.of(tester.element(find.text('Aina'))).pop();
      await settle(tester);
      expect(find.text('Friendly and punctual'), findsNothing);
      expect(find.textContaining('pending'), findsNothing);
    },
  );
  polishWidgets('Profile opens reviews and feedback directly', (tester) async {
    final social = OwnSocialFixture();
    addTearDown(social.updates.events.close);
    await mount(tester, ProfilePage(socialService: social));
    await tester.scrollUntilVisible(
      find.widgetWithText(ListTile, 'Reviews & feedback'),
      200,
    );
    await tester.ensureVisible(
      find.widgetWithText(ListTile, 'Reviews & feedback'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Reviews & feedback'));
    await settle(tester);
    expect(
      find.text(
        'Reviews are optional. Leave a few stars or a short note whenever you like.',
      ),
      findsOneWidget,
    );
    expect(find.text('Rate & give feedback'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  polishWidgets(
    'admin updates open your profile or the specific marketplace order',
    (tester) async {
      AppNotification update(String ref) => AppNotification(
        id: 'admin',
        type: 'admin_service_cancelled',
        title: 'Update',
        body: 'Please check your updated request.',
        referenceType: ref,
        referenceId: 'order-from-admin',
        isRead: true,
        createdAt: DateTime(2026),
      );
      await mount(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () =>
                      openNotificationTarget(context, update('profile'), false),
                  child: const Text('Account update'),
                ),
                TextButton(
                  onPressed: () => openNotificationTarget(
                    context,
                    update('marketplace_order'),
                    false,
                  ),
                  child: const Text('Order update'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('Account update'));
      await settle(tester);
      expect(find.byType(ProfilePage), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      await tester.tap(find.text('Order update'));
      await settle(tester);
      expect(
        tester
            .widget<MarketplaceOrderDetailPage>(
              find.byType(MarketplaceOrderDetailPage),
            )
            .orderId,
        'order-from-admin',
      );
    },
  );

  polishWidgets(
    'Marketplace hides sold by default and restores defaults after searching sold',
    (tester) async {
      final s = MarketFixture();
      addTearDown(s.events.close);
      await mount(tester, MarketplacePage(service: s));
      expect(tester.widget<AppBar>(find.byType(AppBar)).centerTitle, true);
      expect(find.text('Good finds. Campus prices.'), findsNothing);
      expect(find.byType(AccountModeButton), findsNothing);
      await reveal(tester, 'Campus textbook');
      await tester.enterText(find.byType(TextField), 'lamp');
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
      expect(find.text('Study lamp'), findsOneWidget);
      expect(find.text('Campus textbook'), findsNothing);
      await tester.enterText(find.byType(TextField), 'backpack');
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
      expect(find.text('Old backpack'), findsOneWidget);
      expect(find.text('SOLD'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await settle(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(find.text('Old backpack'), findsNothing);
      await tester.tap(find.byTooltip('Sort items'));
      await settle(tester);
      await tester.tap(find.text('Price: low to high'));
      await settle(tester);
      final visible = tester
          .widgetList<MarketplaceListingCard>(
            find.byType(MarketplaceListingCard),
          )
          .map((w) => w.listing.id)
          .toList();
      expect(visible.take(2), ['lamp', 'book']);
      expect(visible, ['lamp', 'book']);
      expect(find.text('Old backpack'), findsNothing);
      expect(find.text('My listings & sales'), findsNothing);
    },
  );
  polishWidgets('wishlist retry recovers saved products', (tester) async {
    final s = MarketFixture()..failWishlist = true;
    addTearDown(s.events.close);
    await mount(tester, WishlistPage(service: s));
    expect(find.text('Couldn’t load your wishlist'), findsOneWidget);
    s.failWishlist = false;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('Campus textbook'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  polishWidgets(
    'My Items has no sales tab and cancelling deletion makes no write',
    (tester) async {
      final s = MarketFixture();
      addTearDown(s.events.close);
      await mount(tester, MyListingsPage(service: s));
      expect(find.text('My Items'), findsOneWidget);
      expect(find.text('Sales'), findsNothing);
      expect(find.text('Orders'), findsNothing);
      await tester.tap(find.byTooltip('Listing options').first);
      await settle(tester);
      await tester.tap(find.text('Delete'));
      await settle(tester);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(s.deletes, 0);
    },
  );
  polishWidgets(
    'listing handover fields switch correctly and invalid drafts stay on screen',
    (tester) async {
      await mount(tester, const AddListingPage());
      await reveal(tester, 'Delivery');
      await tester.tap(find.text('Delivery'));
      await settle(tester);
      expect(find.text('KHIDMA Delivery'), findsNothing);
      expect(find.text('Seller arranges delivery'), findsNothing);
      expect(find.textContaining('After the buyer pays'), findsOneWidget);
      expect(find.text('Cash on Delivery'), findsNothing);
      expect(find.text('Item location *'), findsOneWidget);
      await reveal(tester, 'Post listing');
      await tester.tap(find.text('Post listing'));
      await settle(tester);
      expect(
        find.text('Please enter a valid item name and price.'),
        findsOneWidget,
      );
    },
  );
  polishWidgets(
    'order panel leaves chat space available with a keyboard and large text',
    (tester) async {
      final page = Scaffold(
        body: Builder(
          builder: (context) {
            return MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(viewInsets: const EdgeInsets.only(bottom: 300)),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 300),
                child: Column(
                  children: [
                    MarketplaceOrderPanel(
                      order: MarketplaceOrder(
                        id: 'order',
                        listingId: 'book',
                        buyerId: 'qa-rider',
                        sellerId: 'seller',
                        amount: 12,
                        status: 'paid',
                        paymentStatus: 'paid',
                        dealMethod: 'meetup',
                        createdAt: DateTime(2026),
                      ),
                      onViewItem: () {},
                    ),
                    const Expanded(child: Center(child: Text('Conversation'))),
                    const TextField(
                      decoration: InputDecoration(hintText: 'Message'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
      await mount(tester, page, narrow: true);
      await tester.tap(find.text('Order details'));
      await settle(tester);
      expect(find.text('Pay directly to the seller'), findsOneWidget);
      expect(find.text('Conversation'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  polishWidgets(
    'profile editor saves name and pending email from identity card',
    (tester) async {
      final social = OwnSocialFixture();
      final profile = EditProfileFixture();
      addTearDown(social.updates.events.close);
      await mount(
        tester,
        ProfilePage(socialService: social, profileService: profile),
      );
      await tester.tap(find.byTooltip('Edit profile'));
      await settle(tester);
      expect(find.widgetWithText(TextField, 'Email'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Name'),
        'Amir New',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Email'),
        'new@example.invalid',
      );
      profile.fail = true;
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(find.text('Try again later.'), findsOneWidget);
      expect(find.text('Amir New'), findsOneWidget);
      profile.fail = false;
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(profile.savedName, 'Amir New');
      expect(profile.savedEmail, 'new@example.invalid');
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byTooltip('Edit profile'), findsOneWidget);
      expect(find.text('Amir New'), findsOneWidget);
      expect(find.text('amir@example.invalid'), findsOneWidget);
      expect(
        find.textContaining('Confirm new@example.invalid'),
        findsOneWidget,
      );
    },
  );
  polishWidgets(
    'item details are flat and preserve handover and buyer actions',
    (tester) async {
      final s = MarketFixture();
      addTearDown(s.events.close);
      await mount(
        tester,
        ListingDetailPage(listing: marketItems.first, service: s),
      );
      expect(find.byType(CampusPanel), findsNothing);
      await reveal(tester, 'Chat with Seller');
      expect(find.text('Chat with Seller'), findsOneWidget);
      expect(find.text('Confirm Meetup Order'), findsNothing);
      expect(find.text('Buy Now'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  for (final fulfillment in ['seller', 'khidma']) {
    polishWidgets(
      'Delivery listing defers shipping and offers Chat and Buy for legacy listing: $fulfillment',
      (tester) async {
        final item = MarketplaceListing(
          id: 'delivery-item',
          sellerId: 'seller',
          name: 'New headphones',
          price: 25,
          status: 'available',
          dealMethod: 'delivery',
          fulfillmentMethod: fulfillment,
          condition: 'brand_new',
          pickupName: 'Library',
          pickupLat: 2.22,
          pickupLng: 102.45,
          createdAt: DateTime(2026, 12, 19),
        );
        final service = DeliveryListingFixture(item);
        addTearDown(service.events.close);
        await mount(tester, ListingDetailPage(listing: item, service: service));
        await reveal(tester, 'Buy Now');
        expect(find.text('Buy Now'), findsOneWidget);
        expect(find.text('Chat with Seller'), findsOneWidget);
        expect(
          find.textContaining('After payment, the seller chooses'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final page in [
    'browse',
    'wishlist',
    'shop',
    'add',
    'edit',
    'details',
    'purchases',
    'profile',
  ]) {
    polishWidgets('$page fits a narrow display with enlarged text', (
      tester,
    ) async {
      final s = MarketFixture();
      final social = OwnSocialFixture();
      addTearDown(s.events.close);
      addTearDown(social.updates.events.close);
      final child = switch (page) {
        'browse' => MarketplacePage(service: s),
        'wishlist' => WishlistPage(service: s),
        'shop' => MyListingsPage(service: s),
        'add' => const AddListingPage(),
        'edit' => EditListingPage(listing: marketItems.first),
        'details' => ListingDetailPage(listing: marketItems.first, service: s),
        'purchases' => MarketplacePurchasesPage(service: s),
        _ => ProfilePage(socialService: social),
      };
      await mount(tester, child, narrow: true);
      expect(tester.takeException(), isNull);
      for (var i = 0; i < 4; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -260));
        await settle(tester);
        expect(tester.takeException(), isNull);
      }
    });
  }
}

class EditProfileFixture extends ProfileService {
  bool fail = false;
  String? savedName, savedEmail;
  @override
  Future<ProfileInfo?> getProfile(String id) async =>
      const ProfileInfo(name: 'Amir', email: 'amir@example.invalid');
  @override
  Future<ProfileUpdate> updateDetails({
    required String name,
    required String email,
  }) async {
    if (fail) throw const ProfileUpdateException('Try again later.');
    savedName = name;
    savedEmail = email;
    return ProfileUpdate(
      name: name,
      email: 'amir@example.invalid',
      pendingEmail: email,
    );
  }
}
