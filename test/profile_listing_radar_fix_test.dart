import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/shared_resource.dart';
import 'package:fyptest/pages/profilepage.dart';
import 'package:fyptest/pages/public_profile_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/widgets/khidma_design.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/profile_identity_header.dart';
import 'package:fyptest/widgets/listing_photos.dart';

import 'carpool_service_test.dart' show clientFor;
import 'radar_publication_flow_test.dart' show reply;
import 'profile_marketplace_polish_test.dart' show initializePolishBackend;

class ProfilePreviewFixture implements CampusService {
  @override
  String get userId => 'self';
  @override
  Future<Map<String, dynamic>?> preview(SharedResource resource) async => {
    'title': 'Ameen',
    'detail': 'Campus member',
    'avatar_url': null,
  };
  @override
  Stream<T> watch<T>(Future<T> Function() query) => Stream.fromFuture(query());
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class EmptyProfileInventory implements MarketplaceService {
  @override
  Stream<List<MarketplaceListing>> watchSellerListings(String userId) =>
      Stream.value(const []);
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

Map<String, dynamic> legacyPin(String id, {String? image}) => {
  'id': id,
  'resource_id': id,
  'kind': 'listing',
  'title': 'Existing book',
  'lat': 2.2,
  'lng': 102.4,
  'details': {'item_location': 'Library', 'image_url': ?image},
};

void main() {
  setUpAll(initializePolishBackend);
  tearDownAll(() => Supabase.instance.dispose());
  for (final dark in [false, true]) {
    testWidgets(
      'Profile identity keeps readable text with an inherited white style: dark=$dark',
      (tester) async {
        final palette = KhidmaPalette(dark: dark);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? KhidmaTheme.dark() : KhidmaTheme.light(),
            home: Scaffold(
              body: DefaultTextStyle(
                style: const TextStyle(color: Colors.white),
                child: ProfileIdentityCard(
                  name: 'Ameen',
                  email: 'ameen@example.invalid',
                  roleLabel: 'Student',
                  avatarUrl: null,
                  onTapAvatar: () {},
                  onEdit: () {},
                ),
              ),
            ),
          ),
        );
        final name = tester.renderObject<RenderParagraph>(find.text('Ameen'));
        final email = tester.renderObject<RenderParagraph>(
          find.text('ameen@example.invalid'),
        );
        expect(name.text.style!.color, palette.ink);
        expect(email.text.style!.color, palette.mutedInk);
        final contrast =
            (palette.ink.computeLuminance() + .05) /
            (palette.card.computeLuminance() + .05);
        expect(contrast > 1 ? contrast : 1 / contrast, greaterThan(4.5));
      },
    );

    testWidgets(
      'Public profile uses the current palette for text and its header: dark=$dark',
      (tester) async {
        final palette = KhidmaPalette(dark: dark);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? KhidmaTheme.dark() : KhidmaTheme.light(),
            home: PublicProfilePage(
              userId: 'self',
              service: ProfilePreviewFixture(),
              marketplaceService: EmptyProfileInventory(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final name = tester.renderObject<RenderParagraph>(find.text('Ameen'));
        expect(name.text.style!.color, palette.ink);
        final header = tester.widget<Material>(
          find
              .descendant(
                of: find.byType(ProfileIdentityHeader),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(header.color, palette.card);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final photos in [
    <String>[],
    ['old-cover', 'second'],
  ]) {
    testWidgets(
      'Listing upload preview stays full width and large with ${photos.length} photos',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 320,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: ListingPhotoPicker(
                    urls: photos,
                    files: const [],
                    onChanged: (_, _) {},
                  ),
                ),
              ),
            ),
          ),
        );
        final size = tester.getSize(
          find.byKey(const ValueKey('listing-photo-preview')),
        );
        expect(size, const Size(280, 240));
        if (photos.isNotEmpty) {
          expect(find.text('1 / 2'), findsOneWidget);
          await tester.drag(find.byType(PageView), const Offset(-300, 0));
          await tester.pumpAndSettle();
          expect(find.text('2 / 2'), findsOneWidget);
          expect(tester.getSize(find.byType(PageView)), const Size(280, 240));
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  test('Legacy Radar reads existing listing covers in one scoped Marketplace request', () async {
    final lookups = <Uri>[];
    final client = await clientFor((request) async {
      if (request.url.path.endsWith('campus_radar_version')) {
        return reply(request, 4);
      }
      if (request.url.path.endsWith('campus_radar')) {
        return reply(request, [legacyPin('old-a'), legacyPin('old-b')]);
      }
      lookups.add(request.url);
      return reply(request, [
        {'id': 'old-a', 'image_url': 'https://example.invalid/a.jpg'},
        {'id': 'old-b', 'image_url': 'https://example.invalid/b.jpg'},
      ]);
    });
    addTearDown(client.dispose);
    final rows = await CampusService(client: client).radar(-90, -180, 90, 180);
    expect(lookups, hasLength(1));
    expect(lookups.single.path, endsWith('/marketplace_listings'));
    expect(lookups.single.queryParameters['select'], 'id,image_url');
    expect(
      lookups.single.queryParameters['id']!.replaceAll('"', ''),
      'in.(old-a,old-b)',
    );
    expect(lookups.single.queryParameters['status'], 'eq.available');
    expect(rows.map((r) => (r['details'] as Map)['image_url']), [
      'https://example.invalid/a.jpg',
      'https://example.invalid/b.jpg',
    ]);
    expect(rows.first['lat'], 2.2);
    expect(rows.first['details']['item_location'], 'Library');
  });

  test('Radar with cover metadata makes no extra Marketplace reads', () async {
    var calls = 0;
    final client = await clientFor((request) async {
      calls++;
      if (request.url.path.endsWith('campus_radar_version')) {
        return reply(request, 4);
      }
      expect(request.url.path, endsWith('/rpc/campus_radar'));
      return reply(request, [
        legacyPin('item', image: 'https://example.invalid/cover.jpg'),
      ]);
    });
    addTearDown(client.dispose);
    expect(
      (await CampusService(
        client: client,
      ).radar(-90, -180, 90, 180)).single['details']['image_url'],
      'https://example.invalid/cover.jpg',
    );
    expect(calls, 2);
  });

  test(
    'An unavailable legacy photo never removes the public listing pin',
    () async {
      final client = await clientFor((request) async {
        if (request.url.path.endsWith('campus_radar_version')) {
          return reply(request, 4);
        }
        if (request.url.path.endsWith('campus_radar')) {
          return reply(request, [legacyPin('item')]);
        }
        return reply(request, {'message': 'Unavailable', 'code': '42501'}, 403);
      });
      addTearDown(client.dispose);
      final rows = await CampusService(client: client)
          .radar(-90, -180, 90, 180);
      expect(rows, hasLength(1));
      expect(rows.single['id'], 'item');
    },
  );
}
