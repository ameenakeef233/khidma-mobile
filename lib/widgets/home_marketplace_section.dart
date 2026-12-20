import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../pages/listing_detail_page.dart';
import '../services/marketplace_service.dart';
import 'khidma_design.dart';
import 'rated_profile_name.dart';
import 'listing_age.dart';
import '../services/campus_service.dart';
import 'service_state.dart';

class HomeMarketplaceSection extends StatelessWidget {
  const HomeMarketplaceSection({
    super.key,
    required this.onBrowseAll,
    this.service,
    this.onListing,
  });
  final VoidCallback onBrowseAll;
  final MarketplaceService? service;
  final ValueChanged<MarketplaceListing>? onListing;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text('Fresh campus finds', style: KhidmaLayout.sectionTitle),
          ),
          TextButton(onPressed: onBrowseAll, child: const Text('See all')),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        'Pre-loved essentials. Student prices. Yours to discover.',
        style: TextStyle(color: context.khidma.mutedInk, height: 1.5),
      ),
      const SizedBox(height: 16),
      RecoverableStreamBuilder<List<MarketplaceListing>>(
        createStream: (service ?? MarketplaceService()).watchListings,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final items = snapshot.data!
              .where((l) => l.status == 'available')
              .take(6)
              .toList();
          if (items.isEmpty) {
            return KhidmaMenuCard(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.storefront_outlined,
                      size: 32,
                      color: context.khidma.accent,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'The next good find is on its way.',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Visit Marketplace to browse categories or share something you no longer need.',
                      style: TextStyle(
                        color: context.khidma.mutedInk,
                        height: 1.4,
                      ),
                    ),
                    TextButton(
                      onPressed: onBrowseAll,
                      child: const Text('Open Marketplace'),
                    ),
                  ],
                ),
              ),
            );
          }
          final scaler = MediaQuery.textScalerOf(context);
          final height =
              250 +
              (CampusService.enabled
                  ? 42 * MediaQuery.textScalerOf(context).scale(12) / 12
                  : 0) +
              scaler.scale(15) * 2.6 +
              scaler.scale(19) * 1.4 +
              scaler.scale(12) * 3.4;
          return SizedBox(
            height: height,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: KhidmaLayout.itemGap),
              itemBuilder: (context, index) {
                final listing = items[index];
                return _HomeListingCard(
                  listing: listing,
                  onTap: () => onListing != null
                      ? onListing!(listing)
                      : Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ListingDetailPage(listing: listing),
                          ),
                        ),
                );
              },
            ),
          );
        },
      ),
    ],
  );
}

class _HomeListingCard extends StatelessWidget {
  const _HomeListingCard({required this.listing, required this.onTap});
  final MarketplaceListing listing;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final category = switch (listing.category) {
      'books' => 'Books & notes',
      'electronics' => 'Electronics',
      'clothing' => 'Style',
      'food' => 'Food',
      _ => 'Campus find',
    };
    final deal = switch (listing.dealMethod) {
      'delivery' => 'Delivery available',
      'cod' => 'Delivery available',
      _ => 'Meet up on campus',
    };
    return SizedBox(
      width: 230,
      child: Material(
        color: context.khidma.card,
        borderRadius: KhidmaLayout.cardRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 160,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (listing.imageUrl != null)
                      Image.network(
                        listing.imageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _placeholder(),
                      )
                    else
                      _placeholder(),
                    Positioned(
                      left: 12,
                      right: 12,
                      top: 12,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: context.khidma.card.withValues(alpha: .94),
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: Text(
                            category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: context.khidma.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listing.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                      if (CampusService.enabled ||
                          listing.sellerReputation != null)
                        RatedProfileName(
                          userId: listing.sellerId,
                          role: 'seller',
                          reputation: listing.sellerReputation,
                          compact: true,
                          showRating: false,
                        ),
                      Text(
                        [
                          if (listing.conditionLabel != null)
                            listing.conditionLabel!,
                          listingAge(listing.createdAt),
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: context.khidma.mutedInk,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'RM ${listing.price.toStringAsFixed(2)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 19,
                          height: 1.3,
                          fontWeight: FontWeight.w800,
                          color: context.khidma.accent,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        listing.location?.isNotEmpty == true
                            ? listing.location!
                            : 'Campus community',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: context.khidma.mutedInk,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        deal,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: context.khidma.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder() => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        colors: [KhidmaColors.softGreen, Color(0xFFE2CABA)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: const Center(
      child: Icon(
        Icons.shopping_bag_outlined,
        size: 48,
        color: KhidmaColors.accent,
      ),
    ),
  );
}
