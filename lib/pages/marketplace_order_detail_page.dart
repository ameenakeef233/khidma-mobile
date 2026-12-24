import '../widgets/destination_remark.dart';

import 'package:flutter/material.dart';

import '../services/campus_service.dart';
import '../services/marketplace_service.dart';
import '../models/marketplace_order.dart';
import '../models/marketplace_listing.dart';
import '../models/delivery_request.dart';
import '../widgets/activity_details.dart';
import '../widgets/attention_viewed.dart';
import '../widgets/activity_location_card.dart';
import '../widgets/campus_ui.dart';
import '../widgets/khidma_design.dart';
import '../widgets/trip_ui.dart' show PersonChip;
import '../widgets/transaction_review.dart';
import '../widgets/marketplace_ui.dart' show MarketImage;
import 'marketplace_chat_page.dart';
import 'listing_detail_page.dart';
import 'delivery_detail_page.dart';

typedef _OrderDetails = ({
  MarketplaceOrder order,
  MarketplaceListing? listing,
  DeliveryRequest? delivery,
  bool locationError,
});

class MarketplaceOrderDetailPage extends StatefulWidget {
  const MarketplaceOrderDetailPage({
    super.key,
    required this.orderId,
    this.service,
    this.updates,
  });
  final String orderId;
  final MarketplaceService? service;
  final CampusService? updates;
  @override
  State<MarketplaceOrderDetailPage> createState() =>
      _MarketplaceOrderDetailPageState();
}

class _MarketplaceOrderDetailPageState
    extends State<MarketplaceOrderDetailPage> {
  late final market = widget.service ?? MarketplaceService();
  late final updates = widget.updates ?? CampusService();
  Future<_OrderDetails> load() async {
    final order = await market.getOrder(widget.orderId);
    MarketplaceListing? listing;
    DeliveryRequest? delivery;
    var locationError = false;
    try {
      listing = await market.getListing(order.listingId);
    } catch (_) {
      locationError = true;
    }
    if (order.deliveryRequestId != null) {
      try {
        final row = await updates.client
            .from('delivery_requests')
            .select()
            .eq('id', order.deliveryRequestId!)
            .maybeSingle();
        if (row != null) delivery = DeliveryRequest.fromMap(row);
      } catch (_) {
        /* Keep the authorized item location if delivery access is unavailable. */
      }
    }
    return (
      order: order,
      listing: listing,
      delivery: delivery,
      locationError: locationError,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.khidma.background,
    appBar: AppBar(centerTitle: true, title: const Text('Marketplace details')),
    body: CampusFeed<_OrderDetails>(
      service: updates,
      load: load,
      builder: (context, data) {
        final order = data.order,
            listing = data.listing,
            delivery = data.delivery;
        final selling = updates.userId == order.sellerId;
        final chatOnly = !{'paid', 'refunded'}.contains(order.paymentStatus);
        final deliveryPickup = delivery == null
            ? null
            : activityLocation(
                delivery.pickupName,
                delivery.pickupLat,
                delivery.pickupLng,
              );
        final itemLocation = listing == null
            ? null
            : activityLocation(
                listing.pickupName ?? listing.location ?? 'Item location',
                listing.pickupLat,
                listing.pickupLng,
              );
        return AttentionViewed(
          kind: 'receipt',
          id: order.id,
          child: ActivityDetailBody(
            children: [
              if ({'paid', 'refunded'}.contains(order.paymentStatus))
                ActivitySummaryCard(
                  service: 'Marketplace',
                  id: order.id,
                  status: order.status,
                  date: order.createdAt,
                  paymentStatus: order.paymentStatus,
                  dealMethod: order.dealMethod,
                ),
              ActivityLocationCard(
                pickupName:
                    delivery?.pickupName ??
                    listing?.pickupName ??
                    listing?.location,
                destinationName: delivery?.destinationName,
                pickup: deliveryPickup ?? itemLocation,
                destination: delivery == null
                    ? null
                    : activityLocation(
                        delivery.destinationName,
                        delivery.destinationLat,
                        delivery.destinationLng,
                      ),
                pickupLabel: deliveryPickup == null
                    ? 'Item location'
                    : 'Pickup',
                unavailableMessage: data.locationError
                    ? 'The item location could not be loaded. Retry below.'
                    : 'No item location was recorded. Ask the seller in chat.',
              ),
              DestinationRemark(remark: delivery?.destinationRemark),
              ActivitySection(
                title: 'Details',
                icon: Icons.info_outline,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MarketImage(url: listing?.imageUrl, size: 58),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            listing?.name ?? 'Item unavailable',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 28),
                    ActivityFacts(
                      rows: [
                        if (listing?.conditionLabel != null)
                          (label: 'Condition', value: listing!.conditionLabel!),
                        (
                          label: 'Handover',
                          value: order.dealMethod == 'meetup'
                              ? 'Meetup'
                              : order.dealMethod == null
                              ? 'Discuss with seller'
                              : order.sellerShips
                              ? 'Seller arranges delivery'
                              : 'KHIDMA delivery',
                        ),
                      ],
                    ),
                    if (data.locationError)
                      TextButton(
                        onPressed: updates.notifyChanges,
                        child: const Text('Retry item details'),
                      ),
                  ],
                ),
              ),
              ActivitySection(
                title: 'People',
                icon: Icons.person_outline,
                child: PersonChip(
                  userId: selling ? order.buyerId : order.sellerId,
                  subtitle: selling ? 'Buyer' : 'Seller',
                  reputationRole: selling ? 'buyer' : 'seller',
                ),
              ),
              ActivityPaymentCard(
                amount: chatOnly
                    ? listing?.price ?? order.amount
                    : order.amount,
                label: chatOnly ? 'Item price' : 'Total',
                status: chatOnly ? null : order.paymentStatus,
                note: chatOnly
                    ? 'No purchase has been made. Discuss the item with the seller first.'
                    : order.dealMethod == 'meetup'
                    ? 'Arrange payment directly with the seller when you meet.'
                    : order.sellerShips
                    ? 'Confirm delivery and payment arrangements with the seller in chat.'
                    : 'Item and KHIDMA delivery charges are included in your order total.',
              ),
              ActivitySection(
                title: 'Actions',
                icon: Icons.touch_app_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MarketplaceChatPage(
                            orderId: order.id,
                            otherPartyName: selling ? 'Buyer' : 'Seller',
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: const Text('Open chat'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: listing == null
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    ListingDetailPage(listing: listing),
                              ),
                            ),
                      icon: const Icon(Icons.shopping_bag_outlined),
                      label: const Text('View item'),
                    ),
                    if (order.deliveryRequestId != null) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DeliveryDetailPage(
                              requestId: order.deliveryRequestId!,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.delivery_dining_outlined),
                        label: const Text('View delivery'),
                      ),
                    ],
                  ],
                ),
              ),
              if (CampusService.enabled) PurchaseFeedbackCard(order: order),
            ],
          ),
        );
      },
    ),
  );
}
