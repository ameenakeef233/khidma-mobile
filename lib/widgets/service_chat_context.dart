import 'package:flutter/material.dart';

import '../models/service_chat_context.dart';
import '../pages/booking_detail_page.dart';
import '../pages/carpool_ride_detail_page.dart';
import '../pages/delivery_detail_page.dart';
import '../pages/listing_detail_page.dart';
import '../pages/marketplace_chat_page.dart';
import '../services/campus_service.dart';
import '../services/marketplace_service.dart';
import 'campus_ui.dart';
import 'khidma_design.dart';

IconData serviceContextIcon(String kind) => switch (kind) {
  'transport' => Icons.directions_car_outlined,
  'carpool' => Icons.groups_outlined,
  'delivery' => Icons.delivery_dining_outlined,
  _ => Icons.shopping_bag_outlined,
};

class ServiceContextCard extends StatelessWidget {
  const ServiceContextCard({
    super.key,
    required this.details,
    this.onTap,
    this.onClear,
    this.compact = false,
  });
  final ServiceChatContext details;
  final VoidCallback? onTap, onClear;
  final bool compact;
  @override
  Widget build(BuildContext context) => Material(
    color: context.khidma.accent.withValues(alpha: .10),
    borderRadius: BorderRadius.circular(compact ? 12 : 16),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.all(compact ? 10 : 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              serviceContextIcon(details.kind),
              size: 20,
              color: context.khidma.accent,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    details.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: context.khidma.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    details.title,
                    maxLines: compact ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: campusCaption.copyWith(
                      fontSize: 12,
                      color: context.khidma.ink,
                    ),
                  ),
                  Text(
                    '#${details.reference}${compact ? '' : ' · Tap for details'}',
                    style: campusCaption.copyWith(
                      fontSize: 11,
                      color: context.khidma.mutedInk,
                    ),
                  ),
                ],
              ),
            ),
            if (onClear != null)
              IconButton(
                tooltip: 'Switch to normal chat',
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded, size: 20),
              )
            else if (onTap != null)
              const Icon(Icons.chevron_right_rounded, size: 18),
          ],
        ),
      ),
    ),
  );
}

Future<void> showServiceChatDetails(
  BuildContext context,
  ServiceChatContext details, {
  required CampusService service,
  VoidCallback? onReply,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheet) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ServiceContextCard(details: details),
          const SizedBox(height: 12),
          if (details.kind == 'marketplace')
            CampusFeed(
              service: service,
              load: () =>
                  MarketplaceService(client: service.client)
                      .getOrder(details.id),
              builder: (context, order) => MarketplaceOrderPanel(
                order: order,
                onViewItem: () async {
                  final listing = await MarketplaceService(
                    client: service.client,
                  ).getListing(details.targetId);
                  if (listing != null && sheet.mounted) {
                    Navigator.push(
                      sheet,
                      MaterialPageRoute<void>(
                        builder: (_) => ListingDetailPage(listing: listing),
                      ),
                    );
                  }
                },
              ),
            )
          else
            OutlinedButton.icon(
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('View booking'),
              onPressed: () => campusRun('Opening booking…', () async {
                final current = await service.chatContext(
                  details.kind,
                  details.id,
                );
                if (!sheet.mounted) return;
                final Widget page = switch (details.kind) {
                  'transport' => BookingDetailPage(
                    bookingId: details.id,
                    isDriver: current.isProvider,
                  ),
                  'carpool' => CarpoolRideDetailPage(rideId: current.targetId),
                  _ => DeliveryDetailPage(requestId: details.id),
                };
                Navigator.push(
                  sheet,
                  MaterialPageRoute<void>(builder: (_) => page),
                );
              }),
            ),
          if (onReply != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.reply_rounded),
              label: const Text('Message about this service'),
              onPressed: () {
                Navigator.pop(sheet);
                onReply();
              },
            ),
          ],
        ],
      ),
    ),
  ),
);
