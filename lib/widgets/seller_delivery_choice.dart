import 'package:flutter/material.dart';

import '../models/marketplace_order.dart';
import '../services/marketplace_service.dart';
import 'activity_details.dart';
import 'app_overlay.dart';
import 'campus_ui.dart';

class SellerDeliveryChoice extends StatefulWidget {
  const SellerDeliveryChoice({
    super.key,
    required this.order,
    required this.service,
    required this.onChanged,
  });
  final MarketplaceOrder order;
  final MarketplaceService service;
  final VoidCallback onChanged;

  @override
  State<SellerDeliveryChoice> createState() => _SellerDeliveryChoiceState();
}

class _SellerDeliveryChoiceState extends State<SellerDeliveryChoice> {
  bool busy = false;

  Future<void> choose(String method) async {
    if (busy) return;
    final fee = widget.order.shippingFee!.toStringAsFixed(2);
    final confirmed = await campusConfirm(
      context,
      method == 'khidma' ? 'Use KHIDMA delivery?' : 'Send the item yourself?',
      method == 'khidma'
          ? 'The buyer already paid RM $fee for delivery. This pays the runner; you will not be charged again.'
          : 'You receive the RM $fee delivery fee. Arrange your own delivery and cover any extra courier cost. Do not ask the buyer to pay delivery again.',
    );
    if (!confirmed || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.service.chooseShipping(widget.order.id, method);
      widget.onChanged();
    } on MarketplaceException catch (error) {
      await AppOverlay.error('Unable to arrange delivery', error.message);
    } catch (_) {
      await AppOverlay.error(
        'Unable to arrange delivery',
        'Check your connection and try again.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ActivitySection(
    title: 'Ready to send',
    icon: Icons.local_shipping_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Payment received. The buyer has paid RM ${widget.order.shippingFee!.toStringAsFixed(2)} for delivery. How would you like to send this item?',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: busy ? null : () => choose('khidma'),
          icon: const Icon(Icons.delivery_dining_outlined),
          label: Text(busy ? 'Arranging delivery…' : 'Use KHIDMA delivery'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: busy ? null : () => choose('seller'),
          icon: const Icon(Icons.local_shipping_outlined),
          label: const Text('I’ll send it myself'),
        ),
      ],
    ),
  );
}
