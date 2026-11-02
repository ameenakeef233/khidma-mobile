import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/marketplace_service.dart';
import '../widgets/khidma_design.dart';
import 'listing_detail_page.dart';

class WishlistPage extends StatefulWidget {
  const WishlistPage({super.key});

  @override
  State<WishlistPage> createState() => _WishlistPageState();
}

class _WishlistPageState extends State<WishlistPage> {
  final _marketplaceService = MarketplaceService();
  late Future<List<MarketplaceListing>> _future;

  @override
  void initState() {
    super.initState();
    _future = _marketplaceService.getMyWishlist();
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _marketplaceService.getMyWishlist();
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Wishlist')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<MarketplaceListing>>(
          future: _future,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final listings = snapshot.data!;
            if (listings.isEmpty) {
              return ListView(
                children: const [
                  Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(
                      child: Text('Tiada barang dalam wishlist lagi.'),
                    ),
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: listings.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final listing = listings[index];
                return Container(
                  decoration: BoxDecoration(
                    color: KhidmaColors.card,
                    borderRadius: KhidmaLayout.smallRadius,
                    boxShadow: KhidmaLayout.cardShadow,
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: KhidmaColors.softGreen,
                      backgroundImage: listing.imageUrl != null
                          ? NetworkImage(listing.imageUrl!)
                          : null,
                      child: listing.imageUrl == null
                          ? Icon(
                              Icons.shopping_bag_outlined,
                              color: KhidmaColors.primary,
                            )
                          : null,
                    ),
                    title: Text(
                      listing.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'RM ${listing.price.toStringAsFixed(2)} · ${listing.status}',
                    ),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ListingDetailPage(listing: listing),
                        ),
                      );
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}