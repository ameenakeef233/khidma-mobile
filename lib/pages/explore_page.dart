import 'package:flutter/material.dart';

import '../models/shared_resource.dart';
import '../widgets/campus_sharing.dart';
import '../widgets/campus_ui.dart';
import '../widgets/khidma_design.dart';
import 'campus_radar_page.dart';
import 'delivery_page.dart';
import 'marketplacepage.dart';
import 'transportpage.dart';
import 'carpool_page.dart';

class ExplorePage extends StatelessWidget {
  const ExplorePage({super.key});

  void _open(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(centerTitle: true, title: const Text('Explore')),
    body: SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          KhidmaMenuCard(
            child: ListTile(
              leading: const Icon(Icons.radar_rounded),
              title: const Text('Campus Live Radar'),
              subtitle: const Text('Find rides, items and food on the map.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, const CampusRadarPage()),
            ),
          ),
          const SizedBox(height: KhidmaLayout.itemGap),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in const [
                (
                  'carpool',
                  Icons.directions_car_outlined,
                  'Rides',
                  Color(0xFF286B48),
                ),
                (
                  'listing',
                  Icons.shopping_bag_outlined,
                  'For sale',
                  Color(0xFF3263AC),
                ),
                (
                  'food',
                  Icons.restaurant_outlined,
                  'Food spots',
                  Color(0xFFAC5421),
                ),
              ])
                ActionChip(
                  avatar: Icon(entry.$2, color: entry.$4, size: 18),
                  label: Text(entry.$3),
                  onPressed: () =>
                      _open(context, CampusRadarPage(initialFilter: entry.$1)),
                ),
            ],
          ),
          const SizedBox(height: 20),
          const CampusSection('Make your next move'),
          Text(
            'Book a service or find something worth keeping.',
            style: TextStyle(color: context.khidma.mutedInk, height: 1.5),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 650 ? 4 : 2;
              final width =
                  (constraints.maxWidth - (columns - 1) * 12) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final entry in const [
                    (
                      Icons.directions_car_outlined,
                      'Private ride',
                      'A ride on your schedule',
                      TransportPage(),
                    ),
                    (
                      Icons.groups_outlined,
                      'Carpool',
                      'Share the journey',
                      CarpoolPage(),
                    ),
                    (
                      Icons.delivery_dining_outlined,
                      'Delivery',
                      'Food, essentials & parcels',
                      DeliveryPage(),
                    ),
                    (
                      Icons.storefront_outlined,
                      'Marketplace',
                      'Pre-loved, ready for you',
                      MarketplacePage(),
                    ),
                  ])
                    SizedBox(
                      width: width,
                      child: KhidmaMenuCard(
                        child: InkWell(
                          onTap: () => _open(context, entry.$4),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      entry.$1,
                                      color: context.khidma.accent,
                                      size: 27,
                                    ),
                                    const Spacer(),
                                    Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 16,
                                      color: context.khidma.mutedInk,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 24),
                                Text(
                                  entry.$2,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  entry.$3,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    color: context.khidma.mutedInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: EdgeInsets.zero,
            leading: const Icon(Icons.send_outlined, size: 20),
            title: const Text(
              'Share a delivery service',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Send a shortcut to someone on campus',
              style: TextStyle(fontSize: 12),
            ),
            children: [
              for (final entry in const {
                '1001': 'Food',
                '1002': 'Essentials',
                '1003': 'Parcel',
                '1004': 'Other delivery',
              }.entries)
                ListTile(
                  title: Text(entry.value),
                  trailing: const Icon(Icons.send_outlined),
                  onTap: () => showCampusShare(
                    context,
                    SharedResource(
                      'service',
                      '00000000-0000-0000-0000-00000000${entry.key}',
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// The main discovery entry is part of Home; the full Explore page is a detail route.
class HomeExploreSection extends StatelessWidget {
  const HomeExploreSection({
    super.key,
    required this.onOpenExplore,
    required this.onOpenCommunity,
  });
  final VoidCallback onOpenExplore, onOpenCommunity;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text('Explore campus', style: KhidmaLayout.sectionTitle),
          ),
          TextButton(onPressed: onOpenExplore, child: const Text('See all')),
        ],
      ),
      const SizedBox(height: 8),
      const Text('Campus Live Radar', style: KhidmaLayout.sectionTitle),
      const SizedBox(height: KhidmaLayout.itemGap),
      const SizedBox(
        height: 300,
        child: ClipRRect(
          borderRadius: KhidmaLayout.cardRadius,
          child: CampusRadarPage(embedded: true),
        ),
      ),
      const SizedBox(height: KhidmaLayout.itemGap),
      KhidmaMenuCard(
        child: Column(
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: CircleAvatar(
                backgroundColor: context.khidma.softGreen,
                child: Icon(
                  Icons.groups_outlined,
                  color: context.khidma.accent,
                ),
              ),
              title: const Text(
                'Your campus community',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Chat, plan together and share discoveries.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenCommunity,
            ),
          ],
        ),
      ),
    ],
  );
}
