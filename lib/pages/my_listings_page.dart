import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/marketplace_service.dart';
import '../widgets/app_overlay.dart';
import '../widgets/marketplace_listing_card.dart';
import 'edit_listing_page.dart';

class MyListingsPage extends StatefulWidget {
  const MyListingsPage({super.key});

  @override
  State<MyListingsPage> createState() => _MyListingsPageState();
}

class _MyListingsPageState extends State<MyListingsPage> {
  final _marketplaceService = MarketplaceService();

  Future<void> _showOptions(MarketplaceListing listing) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit'),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('Delete', style: TextStyle(color: Colors.red)),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;
    if (action == 'edit') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => EditListingPage(listing: listing)),
      );
    } else if (action == 'delete') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete Listing'),
          content: Text('Padam "${listing.name}"? Tindakan ini kekal.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        try {
          await AppOverlay.run(
            'Deleting listing...',
            () => _marketplaceService.deleteListing(listing.id),
          );
          if (mounted) {
            await AppOverlay.success(
              'Listing deleted',
              'Your listing has been removed.',
            );
          }
        } on MarketplaceException catch (error) {
          if (mounted) {
            await AppOverlay.error('Unable to delete listing', error.message);
          }
        } catch (error) {
          if (mounted) {
            await AppOverlay.error('Something went wrong', error.toString());
          }
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 900
        ? 4
        : width >= 600
        ? 3
        : 2;

    return Scaffold(
      appBar: AppBar(title: const Text('My Listings')),
      body: StreamBuilder<List<MarketplaceListing>>(
        stream: _marketplaceService.watchMyListings(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final listings = snapshot.data!;
          if (listings.isEmpty) {
            return const Center(
              child: Text('Kau belum jual apa-apa barang lagi.'),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: listings.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 0.7,
            ),
            itemBuilder: (context, index) {
              final listing = listings[index];
              return MarketplaceListingCard(
                listing: listing,
                showLike: false,
                onTap: () => _showOptions(listing),
              );
            },
          );
        },
      ),
    );
  }
}