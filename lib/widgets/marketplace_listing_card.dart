import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import 'marketplace_like_control.dart';
import 'khidma_design.dart';
import 'rated_profile_name.dart';
import '../services/campus_service.dart';
import 'listing_age.dart';

class MarketplaceListingCard extends StatelessWidget {
  const MarketplaceListingCard({
    super.key,
    required this.listing,
    required this.onTap,
    this.showLike = true,
    this.compact = false,
    this.onProfile,
    this.showSeller = true,
    this.trailing,
  });

  final MarketplaceListing listing;
  final VoidCallback onTap;
  final bool showLike;
  final bool compact;
  final ValueChanged<String>? onProfile;
  final bool showSeller;
  final Widget? trailing;

  String? get _dealLabel {
    switch (listing.dealMethod) {
      case 'cod':
        return 'Delivery';
      case 'delivery':
        return 'Delivery';
      case 'meetup':
        return 'Meetup';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sold = listing.status == 'sold';
    final deal = _dealLabel;

    return Container(
      decoration: BoxDecoration(
        color: context.khidma.card,
        borderRadius: KhidmaLayout.cardRadius,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: listing.imageUrl != null
                        ? Image.network(
                            listing.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => Container(
                              color: context.khidma.softGreen,
                              child: Icon(
                                Icons.image_not_supported_outlined,
                                color: context.khidma.primary,
                              ),
                            ),
                          )
                        : Container(
                            color: context.khidma.softGreen,
                            child: Icon(
                              Icons.shopping_bag_outlined,
                              color: context.khidma.primary,
                              size: 32,
                            ),
                          ),
                  ),
                  if (sold)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.5),
                        alignment: Alignment.center,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: compact ? 8 : 14,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'SOLD',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                              fontSize: compact ? 10 : 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (deal != null && !sold && !compact)
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          deal,
                          style: TextStyle(
                            color: context.khidma.primary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  if (trailing != null)
                    Positioned(top: 4, right: 4, child: trailing!)
                  else if (showLike)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: _LikeBadge(listingId: listing.id),
                    ),
                ],
              ),
            ),
            Padding(
              padding: compact
                  ? const EdgeInsets.all(8)
                  : const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    listing.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: compact ? 12 : 15,
                      height: 1.15,
                      color: context.khidma.ink,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'RM ${listing.price.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: compact ? 14 : 18,
                      color: context.khidma.accent,
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(height: 5),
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
                  ],
                  if (!compact &&
                      showSeller &&
                      (CampusService.enabled ||
                          listing.sellerReputation != null))
                    RatedProfileName(
                      userId: listing.sellerId,
                      role: 'seller',
                      reputation: listing.sellerReputation,
                      compact: true,
                      showRating: false,
                      onOpen: onProfile == null
                          ? null
                          : () => onProfile!(listing.sellerId),
                    ),
                  if (!compact &&
                      listing.location != null &&
                      listing.location!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 13,
                          color: context.khidma.mutedInk,
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            listing.location!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.khidma.mutedInk,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LikeBadge extends StatelessWidget {
  const _LikeBadge({required this.listingId});
  final String listingId;

  @override
  Widget build(BuildContext context) =>
      MarketplaceLikeControl(listingId: listingId, compact: true);
}
