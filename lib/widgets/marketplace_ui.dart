import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/campus_service.dart';
import 'campus_ui.dart';
import 'khidma_design.dart';
import 'rated_profile_name.dart';
import 'listing_age.dart';

/// Shared marketplace controls, including large-text layouts.
class MarketTabs<T> extends StatelessWidget {
  const MarketTabs({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });
  final List<ButtonSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final large = MediaQuery.textScalerOf(context).scale(14) > 20;
      final control = SegmentedButton<T>(
        showSelectedIcon: false,
        segments: segments,
        selected: {selected},
        onSelectionChanged: (values) => onChanged(values.single),
      );
      if (!large) return SizedBox(width: double.infinity, child: control);
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: control,
        ),
      );
    },
  );
}

class MarketStatusTabs extends StatelessWidget {
  const MarketStatusTabs({
    super.key,
    required this.selected,
    required this.onChanged,
  });
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => MarketTabs<String>(
    selected: selected,
    onChanged: onChanged,
    segments: [
      for (final filter in const [
        ('all', 'All'),
        ('available', 'Available'),
        ('sold', 'Sold'),
      ])
        ButtonSegment(
          value: filter.$1,
          label: Text(filter.$2, key: ValueKey('listing-filter-${filter.$1}')),
        ),
    ],
  );
}

/// Uses the same grid spacing and card proportions throughout the marketplace.
class MarketGrid extends StatelessWidget {
  const MarketGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.shrinkWrap = false,
    this.padding = KhidmaLayout.pagePadding,
    this.extraHeight = 0,
  });
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool shrinkWrap;
  final EdgeInsetsGeometry padding;
  final double extraHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => GridView.builder(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap
          ? const NeverScrollableScrollPhysics()
          : const AlwaysScrollableScrollPhysics(),
      padding: padding,
      gridDelegate: marketGridDelegate(
        context,
        constraints.maxWidth -
            padding.resolve(Directionality.of(context)).horizontal,
        extraHeight: extraHeight,
      ),
      itemCount: itemCount,
      itemBuilder: itemBuilder,
    ),
  );
}

class MarketIntro extends StatelessWidget {
  const MarketIntro({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon = Icons.shopping_bag_outlined,
  });
  final String title, subtitle;
  final IconData icon;
  @override
  Widget build(BuildContext context) =>
      CampusHero(title: title, subtitle: subtitle, icon: icon);
}

class MarketSection extends StatelessWidget {
  const MarketSection({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Material(
    color: context.khidma.card,
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -.3,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!, style: campusCaption.copyWith(fontSize: 12)),
          ],
          const SizedBox(height: 18),
          ...children,
        ],
      ),
    ),
  );
}

class MarketTag extends StatelessWidget {
  const MarketTag(this.label, {super.key, this.active = false});
  final String label;
  final bool active;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: active ? const Color(0xFFEAF1E7) : context.khidma.softGreen,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: active ? const Color(0xFF3C683B) : context.khidma.mutedInk,
      ),
    ),
  );
}

class MarketImage extends StatelessWidget {
  const MarketImage({super.key, this.url, this.size});
  final String? url;
  final double? size;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: url?.isNotEmpty == true
          ? Image.network(
              url!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _placeholder(context),
            )
          : _placeholder(context),
    ),
  );
  Widget _placeholder(BuildContext context) => Container(
    color: context.khidma.softGreen,
    alignment: Alignment.center,
    child: Icon(
      Icons.shopping_bag_outlined,
      size: 30,
      color: context.khidma.accent,
    ),
  );
}

class ListingDealSelector extends StatelessWidget {
  const ListingDealSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.deliveryDetails,
    this.codDetails,
    this.meetupDetails,
  });
  final String value;
  final ValueChanged<String> onChanged;
  final Widget? deliveryDetails, codDetails, meetupDetails;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final option in const [
        (
          'delivery',
          'Delivery',
          'Choose KHIDMA Delivery or arrange shipping yourself.',
        ),
        ('meetup', 'Meetup', 'Buyers chat with you to arrange a meetup.'),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: value == option.$1
                ? context.khidma.softGreen
                : const Color(0xFFFAF7F4),
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                RadioListTile<String>(
                  value: option.$1,
                  groupValue: value,
                  onChanged: (v) => onChanged(v!),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  title: Text(
                    option.$2,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    option.$3,
                    style: campusCaption.copyWith(fontSize: 12),
                  ),
                ),
                if (value == option.$1 &&
                    switch (option.$1) {
                          'delivery' => deliveryDetails,
                          'cod' => codDetails,
                          _ => meetupDetails,
                        } !=
                        null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                    child: switch (option.$1) {
                      'delivery' => deliveryDetails!,
                      'cod' => codDetails!,
                      _ => meetupDetails!,
                    },
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

int marketColumns(BuildContext context, double width) =>
    MediaQuery.textScalerOf(context).scale(14) > 20
    ? 1
    : width >= 880
    ? 4
    : width >= 560
    ? 3
    : width >= 300
    ? 2
    : 1;
SliverGridDelegate marketGridDelegate(
  BuildContext context,
  double width, {
  double extraHeight = 0,
}) {
  final columns = marketColumns(context, width);
  final cell = (width - (columns - 1) * KhidmaLayout.itemGap) / columns;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    mainAxisSpacing: KhidmaLayout.itemGap,
    crossAxisSpacing: KhidmaLayout.itemGap,
    mainAxisExtent:
        cell * .9 +
        (180 + extraHeight) * MediaQuery.textScalerOf(context).scale(14) / 14,
  );
}

class ListingRowCard extends StatelessWidget {
  const ListingRowCard({
    super.key,
    required this.listing,
    required this.onTap,
    this.trailing,
    this.showSeller = true,
  });
  final MarketplaceListing listing;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool showSeller;
  @override
  Widget build(BuildContext context) => Material(
    color: context.khidma.card,
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, c) {
            final stack =
                c.maxWidth < 280 ||
                MediaQuery.textScalerOf(context).scale(14) > 22;
            final details = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        listing.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ),
                    if (trailing != null) trailing!,
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'RM ${listing.price.toStringAsFixed(2)}',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: context.khidma.accent,
                  ),
                ),
                if (showSeller &&
                    (CampusService.enabled || listing.sellerReputation != null))
                  RatedProfileName(
                    userId: listing.sellerId,
                    role: 'seller',
                    reputation: listing.sellerReputation,
                    compact: true,
                    showRating: false,
                  ),
                Text(
                  [
                    if (listing.conditionLabel != null) listing.conditionLabel!,
                    listingAge(listing.createdAt),
                  ].join(' · '),
                  style: campusCaption,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    MarketTag(
                      listing.status == 'sold' ? 'Sold' : 'Available',
                      active: listing.status != 'sold',
                    ),
                    MarketTag(switch (listing.dealMethod) {
                      'delivery' => 'Delivery',
                      'cod' => 'Delivery',
                      _ => 'Meetup',
                    }),
                  ],
                ),
              ],
            );
            if (stack)
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 130,
                    child: MarketImage(url: listing.imageUrl),
                  ),
                  const SizedBox(height: 14),
                  details,
                ],
              );
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MarketImage(url: listing.imageUrl, size: 88),
                const SizedBox(width: 16),
                Expanded(child: details),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class ListingConditionField extends StatelessWidget {
  const ListingConditionField({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final String? value;
  final ValueChanged<String?> onChanged;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: const InputDecoration(
      labelText: 'Condition *',
      prefixIcon: Icon(Icons.sell_outlined),
    ),
    items: [
      for (final entry in MarketplaceListing.conditions.entries)
        DropdownMenuItem(value: entry.key, child: Text(entry.value)),
    ],
    onChanged: onChanged,
  );
}

class ListingFulfillmentField extends StatelessWidget {
  const ListingFulfillmentField({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Who handles delivery?',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      for (final choice in const [
        (
          'khidma',
          'KHIDMA Delivery',
          'A KHIDMA runner collects and delivers. The buyer pays the quoted delivery fee.',
        ),
        (
          'seller',
          'Seller arranges delivery',
          'You choose the courier or deliver it yourself. Agree on any shipping charge and payment in chat.',
        ),
      ])
        RadioListTile<String>(
          contentPadding: EdgeInsets.zero,
          value: choice.$1,
          groupValue: value,
          title: Text(choice.$2, style: const TextStyle(fontSize: 14)),
          subtitle: Text(choice.$3, style: campusCaption),
          onChanged: (v) => onChanged(v!),
        ),
    ],
  );
}
