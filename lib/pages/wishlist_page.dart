
import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/marketplace_service.dart';
import '../widgets/marketplace_ui.dart';
import '../widgets/campus_ui.dart';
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
    appBar: AppBar(
      centerTitle: true,
      title: const Text('Wishlist'),
    ),
    body: RefreshIndicator(
      onRefresh: _refresh,
      child: FutureBuilder<List<MarketplaceListing>>(
        future: _future,
        builder: (context, snapshot) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              const SizedBox(height: 20),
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
              else
                for (final listing in snapshot.data!)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: ListingRowCard(
                      listing: listing,
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ListingDetailPage(listing: listing),
                          ),
                        );
                        if (mounted) await _refresh();
                      },
                    ),
                  ),
            ],
          );
        },
      ),
    ),
  );
}
