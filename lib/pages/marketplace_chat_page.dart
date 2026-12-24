import '../widgets/attention_viewed.dart';
import '../widgets/khidma_design.dart';

import 'package:flutter/material.dart';

import '../models/marketplace_order.dart';
import 'service_conversation_page.dart';
import '../widgets/meetup_payment_notice.dart';
import '../services/campus_service.dart';
import '../widgets/transaction_review.dart';
import '../widgets/campus_ui.dart';
import '../widgets/rated_profile_name.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

class MarketplaceChatPage extends StatelessWidget {
  const MarketplaceChatPage({
    super.key,
    required this.orderId,
    required this.otherPartyName,
    this.otherPartyId,
  });
  final String orderId, otherPartyName;
  final String? otherPartyId;
  @override
  Widget build(BuildContext context) =>
      ServiceConversationPage(kind: 'marketplace', id: orderId);
}

class MarketplaceOrderPanel extends StatelessWidget {
  const MarketplaceOrderPanel({
    super.key,
    required this.order,
    required this.onViewItem,
  });
  final MarketplaceOrder order;
  final VoidCallback onViewItem;
  @override
  Widget build(BuildContext context) {
    if (!{'paid', 'refunded'}.contains(order.paymentStatus)) {
      return Material(
        color: context.khidma.card,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          leading: const Icon(Icons.shopping_bag_outlined),
          title: const Text('About this item'),
          subtitle: Text('RM ${order.amount.toStringAsFixed(2)}'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onViewItem,
        ),
      );
    }
    return AttentionViewed(
      kind: 'receipt',
      id: order.id,
      child: Material(
        color: context.khidma.card,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          title: const Text(
            'Order details',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            'RM ${order.amount.toStringAsFixed(2)} · ${order.paymentStatus == 'paid' ? 'Paid' : 'Unpaid'}${order.dealMethod == 'meetup' ? ' · Pay seller directly' : ''}',
            style: campusCaption.copyWith(fontSize: 12),
          ),
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    (MediaQuery.sizeOf(context).height -
                        MediaQuery.viewInsetsOf(context).bottom) *
                    .28,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (CampusService.enabled)
                      RatedProfileName(
                        userId:
                            Supabase.instance.client.auth.currentUser?.id ==
                                order.sellerId
                            ? order.buyerId
                            : order.sellerId,
                        role:
                            Supabase.instance.client.auth.currentUser?.id ==
                                order.sellerId
                            ? 'buyer'
                            : 'seller',
                      ),
                    if (order.dealMethod == 'meetup')
                      const MeetupPaymentNotice(),
                    if (order.sellerShips)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Seller arranges delivery. Agree on the address, shipping charge and payment in this chat.',
                          style: campusCaption,
                        ),
                      ),
                    if (CampusService.enabled)
                      PurchaseFeedbackCard(order: order),
                    TextButton.icon(
                      onPressed: onViewItem,
                      icon: const Icon(Icons.shopping_bag_outlined),
                      label: const Text('View item'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
