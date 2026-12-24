import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/marketplace_service.dart';
import '../widgets/marketplace_ui.dart';
import '../widgets/campus_ui.dart';
import '../widgets/khidma_design.dart';
import '../widgets/marketplace_listing_card.dart';
import '../widgets/service_state.dart';
import 'listing_detail_page.dart';

class WishlistPage extends StatefulWidget {
  const WishlistPage({super.key, this.service});
  final MarketplaceService? service;

  @override
  State<WishlistPage> createState() => _WishlistPageState();
}

class _WishlistPageState extends State<WishlistPage> {
  late final _marketplaceService = widget.service ?? MarketplaceService();
  late Future<List<MarketplaceListing>> _future;
  String status = 'all';

  @override
  void initState() {
    super.initState();
    _future = _marketplaceService.getMyWishlist();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _future = _marketplaceService.getMyWishlist();
    });
    try {
      await _future;
    } catch (_) {
      // FutureBuilder displays the error and retry action.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.khidma.background,
    appBar: AppBar(centerTitle: true, title: const Text('Wishlist')),
    body: RefreshIndicator(
      onRefresh: _refresh,
      child: FutureBuilder<List<MarketplaceListing>>(
        future: _future,
        builder: (context, snapshot) {
          final items = snapshot.data ?? <MarketplaceListing>[];
          final visible = items
              .where((item) => status == 'all' || item.status == status)
              .toList();
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: KhidmaLayout.pagePadding,
            children: [
              MarketStatusTabs(
                selected: status,
                onChanged: (value) => setState(() => status = value),
              ),
              const SizedBox(height: KhidmaLayout.itemGap),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (snapshot.hasError)
                ServiceState(
                  icon: Icons.wifi_off_outlined,
                  title: 'Couldn’t load your wishlist',
                  message: 'Your saved items will be here when you reconnect.',
                  actionLabel: 'Retry',
                  onAction: _refresh,
                )
              else if ((snapshot.data ?? []).isEmpty)
                const CampusPanel(
                  child: CampusEmpty(
                    Icons.favorite_border_rounded,
                    'A little inspiration, saved',
                    'Tap the heart on a listing to keep it here.',
                  ),
                )
              else if (visible.isEmpty)
                const ServiceState(
                  icon: Icons.favorite_border_rounded,
                  title: 'No saved items in this view',
                  message: 'Choose All to see your other saved items.',
                )
              else
                MarketGrid(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final listing = visible[index];
                    return MarketplaceListingCard(
                      listing: listing,
                      showLike: false,
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ListingDetailPage(listing: listing),
                          ),
                        );
                        if (mounted) await _refresh();
                      },
                    );
                  },
                ),
            ],
          );
        },
      ),
    ),
  );
}
