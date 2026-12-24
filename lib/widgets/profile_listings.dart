import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../pages/listing_detail_page.dart';
import '../pages/profile_listings_page.dart';
import '../services/marketplace_service.dart';
import 'khidma_design.dart';
import 'marketplace_listing_card.dart';
import 'marketplace_ui.dart';
import 'page_refresh.dart';

/// The same public inventory on your own profile and other people's profiles.
class ProfileListings extends StatefulWidget {
  const ProfileListings({
    super.key,
    required this.userId,
    this.service,
    this.preview = true,
  });
  final String userId;
  final MarketplaceService? service;
  final bool preview;

  @override
  State<ProfileListings> createState() => _ProfileListingsState();
}

class _ProfileListingsState extends State<ProfileListings> {
  String status = 'all';
  int generation = 0;
  bool openingAll = false;
  double pullDistance = 0;

  void _openAll() {
    if (openingAll) return;
    openingAll = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ProfileListingsPage(
            userId: widget.userId,
            service: widget.service,
          ),
        ),
      );
      if (mounted) {
        openingAll = false;
        pullDistance = 0;
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.horizontal)
      return false;
    if (notification is ScrollStartNotification) pullDistance = 0;
    if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null) {
      pullDistance =
          (notification.metrics.pixels - notification.metrics.maxScrollExtent)
              .clamp(0, double.infinity);
    }
    if (notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.overscroll > 0) {
      pullDistance += notification.overscroll;
    }
    if (pullDistance >= 72) _openAll();
    return false;
  }

  Widget _card(MarketplaceListing listing) => MarketplaceListingCard(
    key: ValueKey('profile-listing-${listing.id}'),
    listing: listing,
    showLike: false,
    compact: widget.preview,
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ListingDetailPage(listing: listing),
      ),
    ),
  );

  Widget _preview(List<MarketplaceListing> items) => LayoutBuilder(
    builder: (context, constraints) {
      final width = (constraints.maxWidth * .38).clamp(128.0, 148.0);
      final height =
          204 +
          80 *
              (MediaQuery.textScalerOf(context).scale(14) / 14 - 1).clamp(
                0,
                double.infinity,
              );
      final preview = items.take(6).toList();
      return SizedBox(
        height: height.toDouble(),
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ListView.separated(
            key: ValueKey('profile-listings-carousel-${widget.userId}'),
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            itemCount: preview.length + 1,
            separatorBuilder: (_, _) =>
                const SizedBox(width: KhidmaLayout.itemGap),
            itemBuilder: (context, index) {
              if (index < preview.length)
                return SizedBox(width: width, child: _card(preview[index]));
              return SizedBox(
                width: MediaQuery.textScalerOf(context).scale(12) > 16
                    ? 148
                    : 112,
                child: Material(
                  color: context.khidma.softGreen,
                  borderRadius: KhidmaLayout.cardRadius,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _openAll,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: context.khidma.accent,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Pull to see all',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
    },
  );

  Stream<List<MarketplaceListing>> _watch() async* {
    yield* (widget.service ?? MarketplaceService()).watchSellerListings(
      widget.userId,
    );
  }

  @override
  Widget build(BuildContext context) =>
      RefreshStreamBuilder<List<MarketplaceListing>>(
        streamKey: (widget.userId, generation),
        createStream: _watch,
        builder: (context, snapshot) {
          final items =
              (snapshot.data ?? [])
                  .where(
                    (item) =>
                        item.sellerId == widget.userId &&
                        {'available', 'sold'}.contains(item.status),
                  )
                  .toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          final visible = items
              .where((item) => status == 'all' || item.status == status)
              .toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.preview)
                LayoutBuilder(
                  builder: (context, constraints) => Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      const Text('Listings', style: KhidmaLayout.sectionTitle),
                      if (items.isNotEmpty && !snapshot.hasError)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: constraints.maxWidth,
                          ),
                          child: TextButton(
                            onPressed: _openAll,
                            child: Text('View all (${items.length})'),
                          ),
                        ),
                    ],
                  ),
                ),
              if (widget.preview) const SizedBox(height: KhidmaLayout.itemGap),
              if (snapshot.hasError)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => generation++),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Could not load listings. Retry'),
                  ),
                )
              else if (!snapshot.hasData)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(),
                  ),
                )
              else ...[
                if (!widget.preview)
                  MarketStatusTabs(
                    selected: status,
                    onChanged: (value) => setState(() => status = value),
                  ),
                const SizedBox(height: KhidmaLayout.itemGap),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      status == 'all'
                          ? 'No listings yet.'
                          : status == 'sold'
                          ? 'No sold items yet.'
                          : 'No available items right now.',
                      style: TextStyle(color: context.khidma.mutedInk),
                    ),
                  )
                else if (widget.preview)
                  _preview(visible)
                else
                  MarketGrid(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: visible.length,
                    itemBuilder: (context, index) => _card(visible[index]),
                  ),
              ],
            ],
          );
        },
      );
}
