import '../widgets/page_refresh.dart';
import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';

import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/marketplace_service.dart';
import '../widgets/app_overlay.dart';
import '../widgets/marketplace_ui.dart';
import 'listing_detail_page.dart';
import 'my_activity_page.dart';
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
  bool selling = false;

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
      appBar: AppBar(
        centerTitle: true,
        title: const Text('My Listings'),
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
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 20),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('Listings'),
                        icon: Icon(Icons.inventory_2_outlined),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('Sales'),
                        icon: Icon(Icons.receipt_long_outlined),
                      ),
                    ],
                    selected: {selling},
                    onSelectionChanged: (s) =>
                        setState(() => selling = s.single),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
            Expanded(
              child: selling
                  ? MarketplaceOrdersList(
                      selling: true,
                      service: _marketplaceService,
                    )
                  : RecoverableStreamBuilder<List<MarketplaceListing>>(
                      createStream: _marketplaceService.watchMyListings,
                      builder: (context, snapshot) {
                        if (!snapshot.hasData)
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        final listings = snapshot.data!;
                        if (listings.isEmpty)
                          return ServiceState(
                            icon: Icons.storefront_outlined,
                            title: 'Your next sale starts here',
                            message:
                                'Give something you no longer need a new home.',
                            actionLabel: 'Create listing',
                            onAction: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => const AddListingPage(),
                              ),
                            ),
                          );
                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                          itemCount: listings.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 14),
                          itemBuilder: (context, index) {
                            final listing = listings[index];
                            return ListingRowCard(
                              listing: listing,
                              showSeller: false,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      ListingDetailPage(listing: listing),
                                ),
                              ),
                              trailing: IconButton(
                                tooltip: 'Listing options',
                                icon: const Icon(Icons.more_horiz_rounded),
                                onPressed: () => _showOptions(listing),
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
