import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/services/navigation_attention_service.dart';
import 'package:fyptest/services/theme_service.dart';
import 'package:fyptest/services/pending_payment_service.dart';
import 'package:fyptest/widgets/attention_viewed.dart';
import 'package:fyptest/widgets/campus_radar_results.dart';
import 'package:fyptest/widgets/khidma_design.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/listing_photos.dart';
import 'package:fyptest/widgets/radar_photo.dart';

import 'carpool_service_test.dart' show clientFor;
import 'radar_publication_flow_test.dart' show reply;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'theme selection survives a new controller and unknown values use System',
    () async {
      SharedPreferences.setMockInitialValues({
        ThemeService.preferenceKey: 'unknown',
      });
      final first = ThemeService();
      await first.load();
      expect(first.mode, ThemeMode.system);
      await first.setMode(ThemeMode.dark);
      final reopened = ThemeService();
      await reopened.load();
      expect(reopened.mode, ThemeMode.dark);
      await reopened.setMode(ThemeMode.light);
      expect(
        (await SharedPreferences.getInstance()).getString(
          ThemeService.preferenceKey,
        ),
        'light',
      );
      first.dispose();
      reopened.dispose();
    },
  );

  test('listing gallery preserves legacy cover and deduplicates photos', () {
    final listing = MarketplaceListing.fromMap({
      'id': 'item',
      'seller_id': 'seller',
      'created_at': '2026-12-20T00:00:00Z',
      'image_url': 'cover',
      'image_urls': ['cover', 'second', 'second'],
    });
    expect(listing.photos, ['cover', 'second']);
    expect(
      MarketplaceListing.fromMap({
        'id': 'old',
        'seller_id': 'seller',
        'created_at': '2026-12-20T00:00:00Z',
        'image_url': 'old-cover',
      }).photos,
      ['old-cover'],
    );
  });

  test(
    'photo cap is validated before any upload or database request',
    () async {
      var requests = 0;
      final client = await clientFor((request) async {
        requests++;
        return reply(request, {});
      });
      addTearDown(client.dispose);
      await expectLater(
        MarketplaceService(client: client).createListing(
          name: 'Book',
          price: 5,
          dealMethod: 'meetup',
          condition: 'like_new',
          pickupName: 'Library',
          pickupLat: 2,
          pickupLng: 102,
          imageFiles: List.generate(6, (index) => File('/unused-$index.jpg')),
        ),
        throwsA(isA<MarketplaceException>()),
      );
      expect(requests, 0);
    },
  );

  test('five uploads persist an ordered gallery and its cover', () async {
    final dir = await Directory.systemTemp.createTemp('khidma-photos-test-');
    addTearDown(() => dir.delete(recursive: true));
    final files = [
      for (var i = 0; i < 5; i++)
        await File('${dir.path}/$i.jpg').writeAsBytes([1, 2, 3]),
    ];
    Map<String, dynamic>? inserted;
    final uploaded = <String>[];
    final client = await clientFor((request) async {
      if (request.url.path.contains('/storage/v1/object/')) {
        uploaded.add(request.url.path);
        return reply(request, {'Key': request.url.path}, 200);
      }
      inserted = jsonDecode(request.body) as Map<String, dynamic>;
      return reply(request, {}, 201);
    });
    addTearDown(client.dispose);
    await MarketplaceService(client: client).createListing(
      name: 'Book',
      price: 5,
      dealMethod: 'meetup',
      condition: 'like_new',
      pickupName: 'Library',
      pickupLat: 2,
      pickupLng: 102,
      imageFiles: files,
    );
    expect(uploaded, hasLength(5));
    expect(uploaded.toSet(), hasLength(5));
    expect(inserted!['image_urls'], hasLength(5));
    expect(inserted!['image_url'], (inserted!['image_urls'] as List).first);
  });

  test(
    'failed publishing removes newly uploaded photos and leaves no listing',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'khidma-photo-failure-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final file = await File('${dir.path}/cover.jpg').writeAsBytes([1]);
      var cleaned = false;
      final client = await clientFor((request) async {
        if (request.method == 'DELETE') {
          cleaned = true;
          return reply(request, []);
        }
        if (request.url.path.contains('/storage/')) {
          return reply(request, {'Key': 'cover.jpg'});
        }
        return reply(request, {'message': 'Save failed', 'code': '42501'}, 403);
      });
      addTearDown(client.dispose);
      await expectLater(
        MarketplaceService(client: client).createListing(
          name: 'Book',
          price: 5,
          dealMethod: 'meetup',
          condition: 'like_new',
          pickupName: 'Library',
          pickupLat: 2,
          pickupLng: 102,
          imageFiles: [file],
        ),
        throwsA(isA<MarketplaceException>()),
      );
      expect(cleaned, isTrue);
    },
  );

  test(
    'editing retains selected photos and updates the first photo as cover',
    () async {
      Map<String, dynamic>? updated;
      final client = await clientFor((request) async {
        if (request.method == 'GET')
          return reply(request, {
            'seller_id': 'qa-rider',
            'image_url': 'old-cover',
            'image_urls': ['old-cover', 'second'],
          });
        updated = jsonDecode(request.body) as Map<String, dynamic>;
        return reply(request, [
          {'id': 'item'},
        ]);
      });
      addTearDown(client.dispose);
      await MarketplaceService(client: client).updateListing(
        listingId: 'item',
        name: 'Book',
        price: 5,
        dealMethod: 'meetup',
        condition: 'like_new',
        pickupName: 'Library',
        pickupLat: 2,
        pickupLng: 102,
        imageUrls: ['second'],
      );
      expect(updated!['image_urls'], ['second']);
      expect(updated!['image_url'], 'second');
    },
  );

  test(
    'seen writes contain only the supplied item IDs and deduplicate them',
    () async {
      final writes = <Map<String, dynamic>>[];
      final client = await clientFor((request) async {
        expect(request.url.path, endsWith('/rpc/campus_mark_attention_seen'));
        writes.add(jsonDecode(request.body) as Map<String, dynamic>);
        return reply(request, {});
      });
      addTearDown(client.dispose);
      await NavigationAttentionService(
        client: client,
      ).markSeen('withdrawal', ['id1', 'id1']);
      expect(writes, [
        {
          'p_kind': 'withdrawal',
          'p_ids': ['id1'],
        },
      ]);
    },
  );

  test(
    'opening an alert never changes whether an unpaid service requires payment',
    () {
      for (final status in [
        'accepted',
        'in_progress',
        'completed',
        'pending_payment',
      ]) {
        for (final payment in ['unpaid', 'pending', 'failed']) {
          expect(hasPendingPayment(status, payment), isTrue);
        }
        expect(hasPendingPayment(status, 'paid'), isFalse);
      }
      expect(hasPendingPayment('cancelled', 'unpaid'), isFalse);
    },
  );

  testWidgets(
    'offscreen alerts are acknowledged only after scrolling into view',
    (tester) async {
      var writes = 0;
      final client = (await tester.runAsync(
        () => clientFor((request) async {
          writes++;
          return reply(request, {});
        }),
      ))!;
      addTearDown(client.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 260,
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    const SizedBox(height: 340),
                    AttentionViewed(
                      kind: 'withdrawal',
                      id: 'below-fold',
                      service: NavigationAttentionService(client: client),
                      child: const SizedBox(
                        height: 60,
                        child: Text('New withdrawal'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(writes, 0);
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -1000),
      );
      await tester.pumpAndSettle();
      expect(writes, 1);
    },
  );

  testWidgets(
    'Appearance switches the running theme without losing widget state',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final service = ThemeService();
      addTearDown(service.dispose);
      final controller = TextEditingController(text: 'Keep my input');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: service,
          builder: (context, _) => MaterialApp(
            theme: KhidmaTheme.light(),
            darkTheme: KhidmaTheme.dark(),
            themeMode: service.mode,
            home: Scaffold(
              body: Column(
                children: [
                  ThemeToggleButton(service: service),
                  TextField(controller: controller),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Switch to dark mode'));
      await tester.pumpAndSettle();
      expect(service.mode, ThemeMode.dark);
      expect(
        Theme.of(tester.element(find.byType(TextField))).brightness,
        Brightness.dark,
      );
      expect(controller.text, 'Keep my input');
      await tester.tap(find.byTooltip('Switch to light mode'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(TextField))).brightness,
        Brightness.light,
      );
    },
  );

  testWidgets(
    'hidden content is not acknowledged; reopening seen content does not write again',
    (tester) async {
      var writes = 0;
      final client = (await tester.runAsync(
        () => clientFor((request) async {
          writes++;
          return reply(request, {});
        }),
      ))!;
      addTearDown(client.dispose);
      final service = NavigationAttentionService(client: client);
      var visible = false;
      late StateSetter toggle;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              toggle = setState;
              return TickerMode(
                enabled: visible,
                child: AttentionViewed(
                  kind: 'withdrawal',
                  id: 'item',
                  service: service,
                  child: const Text('Withdrawal'),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(writes, 0);
      toggle(() => visible = true);
      await tester.pumpAndSettle();
      expect(writes, 1);
      toggle(() => visible = false);
      await tester.pumpAndSettle();
      toggle(() => visible = true);
      await tester.pumpAndSettle();
      expect(writes, 1);
    },
  );

  testWidgets(
    'photo picker removes an existing cover and enforces five slots',
    (tester) async {
      List<String>? remaining;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListingPhotoPicker(
              urls: const ['a', 'b', 'c', 'd', 'e'],
              files: const [],
              onChanged: (urls, files) => remaining = urls,
            ),
          ),
        ),
      );
      expect(find.text('Photos (5/5)'), findsOneWidget);
      expect(find.text('Add photos'), findsNothing);
      await tester.tap(find.byTooltip('Remove photo 1'));
      expect(remaining, ['b', 'c', 'd', 'e']);
    },
  );

  testWidgets('gallery swipes through all saved photos', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 220,
            child: ListingPhotoGallery(urls: ['a', 'b', 'c']),
          ),
        ),
      ),
    );
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-800, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dark Radar displays item photo and driver identity with readable surfaces',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      final rows = [
        {
          'id': 'book',
          'kind': 'listing',
          'title': 'Campus book',
          'details': {
            'image_url': 'https://qa.invalid/book.jpg',
            'price': 5,
            'item_location': 'Library',
          },
        },
        {
          'id': 'ride',
          'kind': 'carpool',
          'title': 'Carpool to town',
          'details': {
            'driver_avatar_url': 'https://qa.invalid/driver.jpg',
            'driver_name': 'Ameen',
            'destination': 'Town',
          },
        },
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.dark(),
          home: Scaffold(
            body: CampusRadarResults(
              rows: rows,
              controller: controller,
              onSelect: (_) {},
              onRefresh: () {},
            ),
          ),
        ),
      );
      expect(find.text('Driver · Ameen'), findsOneWidget);
      expect(find.byType(RadarPhoto), findsNWidgets(2));
      expect(radarPhotoUrl(rows.first), 'https://qa.invalid/book.jpg');
      final card = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('Campus book'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(card.color, const KhidmaPalette(dark: true).card);
      expect(
        Theme.of(tester.element(find.text('Campus book'))).brightness,
        Brightness.dark,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
