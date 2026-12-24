import 'package:flutter/material.dart';

import '../services/marketplace_service.dart';
import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';
import '../widgets/khidma_design.dart';
import '../widgets/page_refresh.dart';
import '../widgets/profile_listings.dart';

/// A seller-scoped inventory, including available and sold items.
class ProfileListingsPage extends StatelessWidget {
  const ProfileListingsPage({super.key, required this.userId, this.service});
  final String userId;
  final MarketplaceService? service;

  @override
  Widget build(BuildContext context) {
    final mode =
        AccountModeScope.maybeOf(context)?.service.mode ??
        AppModeService.currentMode;
    if (mode == AppMode.driver)
      return const ModeRestrictedPage(requiredMode: AppMode.normal);
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(centerTitle: true, title: const Text('Listings')),
      body: PageRefresh(
        child: SingleChildScrollView(
          padding: KhidmaLayout.pagePadding,
          child: ProfileListings(
            userId: userId,
            service: service,
            preview: false,
          ),
        ),
      ),
    );
  }
}
