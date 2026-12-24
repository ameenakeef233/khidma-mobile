import '../widgets/page_refresh.dart';
import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';

import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/marketplace_service.dart';
import '../widgets/app_overlay.dart';
import '../widgets/marketplace_ui.dart';
import '../widgets/marketplace_listing_card.dart';
import '../widgets/khidma_design.dart';
import 'listing_detail_page.dart';
import 'edit_listing_page.dart';
import 'add_listing_page.dart';
import '../widgets/service_state.dart';

class MyListingsPage extends StatefulWidget {
  const MyListingsPage({super.key, this.service});
  final MarketplaceService? service;

  @override
  State<MyListingsPage> createState() => _MyListingsPageState();
}

class _MyListingsPageState extends State<MyListingsPage> {
  late final _marketplaceService = widget.service ?? MarketplaceService();
  String status = 'all';

  Future<void> _showOptions(MarketplaceListing listing) async {
    final action = await showModalBottomSheet<String>(
      showDragHandle: true,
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
          content: Text('Delete "${listing.name}"? This cannot be undone.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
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
            await AppOverlay.error(
              'Something went wrong',
              'Check your connection and try again.',
            );
          }
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (AppModeService.currentMode == AppMode.driver) {
      return const ModeRestrictedPage(requiredMode: AppMode.normal);
    }
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(
        centerTitle: true,
        title: const Text('My Items'),
        actions: [
          IconButton(
            tooltip: 'Add listing',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const AddListingPage()),
            ),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: PageRefresh(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MarketStatusTabs(
                    selected: status,
                    onChanged: (value) => setState(() => status = value),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RecoverableStreamBuilder<List<MarketplaceListing>>(
                createStream: _marketplaceService.watchMyListings,
                builder: (context, snapshot) {
                  if (!snapshot.hasData)
                    return const Center(child: CircularProgressIndicator());
                  final all = snapshot.data!;
                  final listings = all
                      .where((item) => status == 'all' || item.status == status)
                      .toList();
                  if (all.isEmpty)
                    return ServiceState(
                      icon: Icons.storefront_outlined,
                      title: 'Your next sale starts here',
                      message: 'Give something you no longer need a new home.',
                      actionLabel: 'Create listing',
                      onAction: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const AddListingPage(),
                        ),
                      ),
                    );
                  if (listings.isEmpty) {
                    return ServiceState(
                      icon: Icons.inventory_2_outlined,
                      title: status == 'sold'
                          ? 'No sold items yet'
                          : 'No available items',
                      message: 'Choose All to see your other listings.',
                    );
                  }
                  return MarketGrid(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                    itemCount: listings.length,
                    itemBuilder: (context, index) {
                      final listing = listings[index];
                      return MarketplaceListingCard(
                        listing: listing,
                        showLike: false,
                        showSeller: false,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ListingDetailPage(listing: listing),
                          ),
                        ),
                        trailing: Material(
                          color: context.khidma.card,
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: 'Listing options',
                            icon: const Icon(Icons.more_horiz_rounded),
                            onPressed: () => _showOptions(listing),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
