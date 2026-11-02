import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/marketplace_service.dart';
import 'khidma_design.dart';

class MarketplaceListingCard extends StatelessWidget {
  const MarketplaceListingCard({
    super.key,
    required this.listing,
    required this.onTap,
    this.showLike = true,
  });

  final MarketplaceListing listing;
  final VoidCallback onTap;
  final bool showLike;

  String? get _dealLabel {
    switch (listing.dealMethod) {
      case 'cod':
        return 'COD';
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
        color: KhidmaColors.card,
        borderRadius: BorderRadius.circular(20),
        boxShadow: KhidmaLayout.cardShadow,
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
                              color: KhidmaColors.softGreen,
                              child: Icon(
                                Icons.image_not_supported_outlined,
                                color: KhidmaColors.primary,
                              ),
                            ),
                          )
                        : Container(
                            color: KhidmaColors.softGreen,
                            child: Icon(
                              Icons.shopping_bag_outlined,
                              color: KhidmaColors.primary,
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'SOLD',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (deal != null && !sold)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          deal,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  if (showLike)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: _LikeBadge(listingId: listing.id),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'RM ${listing.price.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: KhidmaColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    listing.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  if (listing.location != null &&
                      listing.location!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 13,
                          color: KhidmaColors.mutedInk,
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            listing.location!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: KhidmaColors.mutedInk,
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
  Widget build(BuildContext context) {
    final marketplaceService = MarketplaceService();
    return StreamBuilder<int>(
      stream: marketplaceService.watchLikeCount(listingId),
      builder: (context, countSnapshot) {
        final count = countSnapshot.data ?? 0;
        return StreamBuilder<bool>(
          stream: marketplaceService.watchIsLikedByMe(listingId),
          builder: (context, likedSnapshot) {
            final isLiked = likedSnapshot.data ?? false;
            return GestureDetector(
              onTap: () => marketplaceService.toggleLike(listingId, isLiked),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedScale(
                      scale: isLiked ? 1.2 : 1.0,
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOut,
                      child: Icon(
                        isLiked ? Icons.favorite : Icons.favorite_border,
                        color: isLiked ? Colors.red : Colors.grey,
                        size: 14,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text('$count', style: const TextStyle(fontSize: 11)),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}