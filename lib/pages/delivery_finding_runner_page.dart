import 'package:flutter/material.dart';

import '../models/delivery_request.dart';
import '../services/delivery_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/service_state.dart';
import '../widgets/trip_ui.dart';
import 'delivery_detail_page.dart';

class DeliveryFindingRunnerPage extends StatefulWidget {
  const DeliveryFindingRunnerPage({
    super.key,
    required this.requestId,
    this.deliveryService,
  });

  final String requestId;
  final DeliveryService? deliveryService;

  @override
  State<DeliveryFindingRunnerPage> createState() =>
      _DeliveryFindingRunnerPageState();
}

class _DeliveryFindingRunnerPageState extends State<DeliveryFindingRunnerPage> {
  late final _deliveryService = widget.deliveryService ?? DeliveryService();
  late Stream<DeliveryRequest?> _requestStream = _deliveryService.watchRequest(
    widget.requestId,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(
        title: const Text('Delivery Status'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: StreamBuilder<DeliveryRequest?>(
        stream: _requestStream,
        builder: (context, snapshot) {
          if (snapshot.hasError ||
              snapshot.connectionState == ConnectionState.done) {
            return Center(
              child: TextButton(
                onPressed: () => setState(
                  () => _requestStream = _deliveryService.watchRequest(
                    widget.requestId,
                  ),
                ),
                child: const Text('Unable to load delivery. Retry'),
              ),
            );
          }
          final request = snapshot.data;
          if (request == null) {
            return snapshot.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator())
                : const Center(child: Text('Delivery request not found.'));
          }
          return _DeliveryStatusView(request: request);
        },
      ),
    );
  }
}

class _DeliveryStatusView extends StatelessWidget {
  const _DeliveryStatusView({required this.request});
  final DeliveryRequest request;

  @override
  Widget build(BuildContext context) {
    final (title, detail, icon) = switch (request.status) {
      'pending_payment' => (
        'Complete your payment',
        'Open delivery details to continue with payment.',
        Icons.payments_outlined,
      ),
      'accepted' => (
        'Runner found!',
        'Your runner is getting ready for your request.',
        Icons.check_circle_outline,
      ),
      'purchased' => (
        'Items purchased',
        'Your runner has purchased your items.',
        Icons.shopping_bag_outlined,
      ),
      'awaiting_approval' => (
        'Review your purchase',
        'Check the receipt and approve the item cost to continue.',
        Icons.receipt_long_outlined,
      ),
      'in_progress' => (
        'Delivery in progress',
        'Your runner is on the way to your destination.',
        Icons.delivery_dining_outlined,
      ),
      'completed' => (
        'Delivery completed',
        'Your delivery is saved in My Activity.',
        Icons.task_alt,
      ),
      'cancelled' => (
        'Request cancelled',
        'You can book another delivery whenever you need one.',
        Icons.cancel_outlined,
      ),
      _ => (
        'Finding runner...',
        'You can leave this screen. Track your request in My Activity.',
        Icons.delivery_dining_outlined,
      ),
    };
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ServiceState(icon: icon, title: title, message: detail),
              if (request.status == 'finding_driver')
                const LinearProgressIndicator(minHeight: 3),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RouteBlock(
                        pickup: request.pickupName,
                        destination: request.destinationName,
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Service fee · RM ${request.fare.toStringAsFixed(2)}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(
                  request.status == 'pending_payment'
                      ? 'Continue to payment'
                      : 'View delivery details',
                ),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DeliveryDetailPage(requestId: request.id),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.maybePop(context),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
