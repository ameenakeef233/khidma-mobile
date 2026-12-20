import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/marketplace_listing.dart';
import 'package:fyptest/models/marketplace_order.dart';
import 'package:fyptest/services/marketplace_service.dart';
import 'package:fyptest/widgets/listing_age.dart';

import 'carpool_service_test.dart' show clientFor;
import 'radar_publication_flow_test.dart' show reply;

void main() {
  test('listing age uses hours, days and calendar months', () {
    final now = DateTime.utc(2026, 12, 20, 12);
    expect(listingAge(now, now: now), 'Just now');
    expect(listingAge(now.add(const Duration(days: 1)), now: now), 'Just now');
    expect(
      listingAge(now.subtract(const Duration(minutes: 2)), now: now),
      '2 minutes ago',
    );
    expect(
      listingAge(now.subtract(const Duration(hours: 1)), now: now),
      '1 hour ago',
    );
    expect(
      listingAge(now.subtract(const Duration(hours: 23)), now: now),
      '23 hours ago',
    );
    expect(
      listingAge(now.subtract(const Duration(days: 2)), now: now),
      '2 days ago',
    );
    expect(
      listingAge(DateTime.utc(2026, 10, 20, 12), now: now),
      '2 months ago',
    );
    expect(listingAge(DateTime.utc(2025, 12, 20, 12), now: now), '1 year ago');
  });

  test(
    'seller choice and mandatory item location persist for either handover',
    () async {
      final writes = <Map<String, dynamic>>[];
      final client = await clientFor((request) async {
        writes.add(jsonDecode(request.body) as Map<String, dynamic>);
        return reply(request, {}, 201);
      });
      addTearDown(client.dispose);
      final service = MarketplaceService(client: client);
      for (final method in ['meetup', 'delivery']) {
        await service.createListing(
          name: 'Book',
          price: 5,
          condition: 'like_new',
          dealMethod: method,
          fulfillmentMethod: method == 'delivery' ? 'seller' : null,
          pickupName: 'Library',
          pickupLat: 2.22,
          pickupLng: 102.45,
          radarLocationPublic: true,
        );
      }
      expect(writes[0]['pickup_name'], 'Library');
      expect(writes[0]['pickup_lat'], 2.22);
      expect(writes[0]['fulfillment_method'], isNull);
      expect(writes[1]['fulfillment_method'], 'seller');
      expect(writes[1]['condition'], 'like_new');
      expect(writes[1]['radar_location_public'], true);
      await expectLater(
        service.createListing(
          name: 'Book',
          price: 5,
          condition: 'like_new',
          dealMethod: 'meetup',
        ),
        throwsA(isA<MarketplaceException>()),
      );
      await expectLater(
        service.createListing(
          name: 'Book',
          price: 5,
          condition: 'invented',
          dealMethod: 'meetup',
          pickupName: 'Library',
          pickupLat: 2,
          pickupLng: 102,
        ),
        throwsA(isA<MarketplaceException>()),
      );
      await expectLater(
        service.createListing(
          name: 'Book',
          price: 5,
          condition: 'like_new',
          dealMethod: 'delivery',
          pickupName: 'Library',
          pickupLat: 2,
          pickupLng: 102,
        ),
        throwsA(isA<MarketplaceException>()),
      );
      expect(writes, hasLength(2));
    },
  );

  test('legacy listing has no invented condition; order uses its snapshot', () {
    final listing = MarketplaceListing.fromMap({
      'id': 'item',
      'seller_id': 'seller',
      'created_at': '2026-12-20T00:00:00Z',
    });
    expect(listing.conditionLabel, isNull);
    expect(listing.radarLocationPublic, false);
    final order = MarketplaceOrder.fromMap({
      'id': 'order',
      'listing_id': 'item',
      'buyer_id': 'buyer',
      'seller_id': 'seller',
      'amount': 5,
      'deal_method': 'delivery',
      'fulfillment_method': 'seller',
      'created_at': '2026-12-20T00:00:00Z',
    });
    expect(order.sellerShips, true);
  });
}
