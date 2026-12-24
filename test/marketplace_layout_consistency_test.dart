import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/my_activity_page.dart';
import 'package:fyptest/pages/my_listings_page.dart';
import 'package:fyptest/pages/profilepage.dart';
import 'package:fyptest/pages/public_profile_page.dart';
import 'package:fyptest/pages/wishlist_page.dart';
import 'package:fyptest/services/app_mode_service.dart';
import 'package:fyptest/widgets/app_mode_host.dart';
import 'package:fyptest/widgets/khidma_design.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/marketplace_listing_card.dart';
import 'package:fyptest/widgets/marketplace_ui.dart';
import 'package:fyptest/widgets/profile_listings.dart';

import 'community_profiles_test.dart' show ProfileCampus;
import 'profile_listings_test.dart' show Inventory;
import 'profile_marketplace_polish_test.dart'
    show MarketFixture, initializePolishBackend, polishWidgets;

class PreviewMode extends AppModeService {
  PreviewMode(this.value) : super(client: Supabase.instance.client);
  final AppMode value;
  @override
  AppMode get mode => value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializePolishBackend();
    final fonts = Platform.environment['KHIDMA_MOBILE_PREVIEW_FONTS'];
    if (fonts != null) {
      for (final font in [
        ('Roboto', 'Roboto-Regular.ttf'),
        ('MaterialIcons', 'MaterialIcons-Regular.otf'),
      ]) {
        final loader = FontLoader(font.$1)
          ..addFont(
            File('$fonts/${font.$2}')
                .readAsBytes()
                .then((bytes) => ByteData.sublistView(bytes)),
          );
        await loader.load();
      }
    }
  });
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> mount(
    WidgetTester tester,
    Widget page, {
    bool large = false,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = Size(large ? 320 : 390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var pageTheme = theme ?? KhidmaTheme.light();
    if (Platform.environment['KHIDMA_MOBILE_PREVIEW_FONTS'] != null) {
      pageTheme = pageTheme.copyWith(
        textTheme: pageTheme.textTheme.apply(fontFamily: 'Roboto'),
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: pageTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(large ? 1.8 : 1)),
          child: child!,
        ),
        home: RepaintBoundary(
          key: const ValueKey('market-preview'),
          child: page,
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
  }

  for (final own in [true, false]) {
    for (final mode in AppMode.values) {
      polishWidgets(
        '${own ? 'Own' : 'Public'} profile shows inventory only in $mode mode',
        (tester) async {
          final inventory = Inventory();
          final account = PreviewMode(mode);
          addTearDown(account.dispose);
          addTearDown(inventory.changes.close);
          await mount(
            tester,
            AccountModeScope(
              service: account,
              open: ({VoidCallback? onProfile}) async {},
              child: own
                  ? ProfilePage(marketplaceService: inventory)
                  : PublicProfilePage(
                      userId: 'seller',
                      service: ProfileCampus(),
                      marketplaceService: inventory,
                    ),
            ),
          );
          expect(
            find.byType(ProfileListings),
            mode == AppMode.normal ? findsOneWidget : findsNothing,
          );
          expect(
            inventory.owners.isEmpty,
            mode == AppMode.driver,
            reason: 'Job mode must not request marketplace inventory.',
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final large in [false, true]) {
    for (final kind in ['listings', 'purchases', 'wishlist']) {
      polishWidgets(
        '$kind uses the shared grid and tabs without overflow: large=$large',
        (tester) async {
          final service = MarketFixture();
          addTearDown(service.events.close);
          final page = switch (kind) {
            'listings' => MyListingsPage(service: service),
            'purchases' => MarketplacePurchasesPage(service: service),
            _ => WishlistPage(service: service),
          };
          await mount(tester, page, large: large);
          expect(find.byType(MarketGrid), findsOneWidget);
          expect(find.byType(SegmentedButton<String>), findsOneWidget);
          final previewDirectory =
              Platform.environment['KHIDMA_MOBILE_PREVIEW_DIR'];
          if (!large && previewDirectory != null) {
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('market-preview')),
            );
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 2);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await Directory(previewDirectory).create(recursive: true);
              await File('$previewDirectory/$kind.png')
                  .writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          if (kind != 'purchases') {
            await tester.ensureVisible(
              find.byKey(const ValueKey('listing-filter-sold')),
            );
            await tester.tap(find.byKey(const ValueKey('listing-filter-sold')));
            await tester.pumpAndSettle();
            final cards = tester.widgetList<MarketplaceListingCard>(
              find.byType(MarketplaceListingCard),
            );
            expect(cards, hasLength(1));
            expect(cards.single.listing.status, 'sold');
            await tester.ensureVisible(
              find.byKey(const ValueKey('listing-filter-all')),
            );
            await tester.tap(find.byKey(const ValueKey('listing-filter-all')));
            await tester.pumpAndSettle();
            expect(
              tester.widget<MarketGrid>(find.byType(MarketGrid)).itemCount,
              3,
            );
          } else {
            expect(find.text('RM 12.00'), findsOneWidget);
            await tester.ensureVisible(find.text('Past'));
            await tester.tap(find.text('Past'));
            await tester.pumpAndSettle();
            expect(find.text('No past orders'), findsOneWidget);
            await tester.ensureVisible(find.text('All'));
            await tester.tap(find.text('All'));
            await tester.pumpAndSettle();
            expect(find.text('View order'), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final dark in [false, true]) {
    polishWidgets(
      'Toolbar buttons share an edge inset in ${dark ? 'dark' : 'light'} mode',
      (tester) async {
        final service = MarketFixture();
        addTearDown(service.events.close);
        final theme = dark ? KhidmaTheme.dark() : KhidmaTheme.light();
        await mount(tester, MyListingsPage(service: service), theme: theme);
        final addPosition = tester.getCenter(find.byTooltip('Add listing')).dx;
        await mount(
          tester,
          PublicProfilePage(
            userId: 'seller',
            service: ProfileCampus(),
            marketplaceService: service,
          ),
          theme: theme,
        );
        final optionsPosition = tester
            .getCenter(find.byTooltip('Profile options'))
            .dx;
        expect(optionsPosition, closeTo(addPosition, .1));
        expect(
          theme.appBarTheme.actionsPadding,
          KhidmaLayout.toolbarActionsPadding,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
