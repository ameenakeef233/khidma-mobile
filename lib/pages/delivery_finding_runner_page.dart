import 'package:flutter/material.dart';

import '../models/delivery_request.dart';
import '../services/delivery_service.dart';
import '../widgets/khidma_design.dart';

class DeliveryFindingRunnerPage extends StatefulWidget {
  const DeliveryFindingRunnerPage({super.key, required this.requestId});

  final String requestId;

  @override
  State<DeliveryFindingRunnerPage> createState() =>
      _DeliveryFindingRunnerPageState();
}

class _DeliveryFindingRunnerPageState
    extends State<DeliveryFindingRunnerPage> {
  final _deliveryService = DeliveryService();
  late Stream<DeliveryRequest?> _requestStream = _deliveryService.watchRequest(widget.requestId);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KhidmaColors.background,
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
          if (snapshot.hasError || snapshot.connectionState == ConnectionState.done) {
            return Center(child: TextButton(
              onPressed: () => setState(() => _requestStream = _deliveryService.watchRequest(widget.requestId)),
              child: const Text('Unable to load delivery. Retry'),
            ));
          }
          final request = snapshot.data;
          if (request == null) {
            return snapshot.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator())
                : const Center(child: Text('Delivery request not found.'));
          }
          switch (request.status) {
            case 'pending_payment':
              return const Center(child: Text('Waiting for payment...'));
            case 'accepted':
            case 'purchased':
            case 'awaiting_approval':
            case 'in_progress':
            case 'completed':
              return _AcceptedView(request: request);
            case 'cancelled':
              return const Center(child: Text('Request cancelled.'));
            default:
              return const _FindingRunnerView();
          }
        },
      ),
    );
  }
}

class _FindingRunnerView extends StatelessWidget {
  const _FindingRunnerView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 20),
          Text(
            'Finding runner...',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      ),
    );
  }
}

class _AcceptedView extends StatelessWidget {
  const _AcceptedView({required this.request});
  final DeliveryRequest request;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 64),
            const SizedBox(height: 16),
            Text(
              request.status == 'completed' ? 'Delivery completed' : request.status == 'in_progress' ? 'Delivery in progress' : request.status == 'awaiting_approval' ? 'Purchase awaiting approval' : 'Runner found!',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text('${request.pickupName} → ${request.destinationName}'),
            const SizedBox(height: 4),
            Text('RM ${request.fare.toStringAsFixed(2)}'),
          ],
        ),
      ),
    );
  }
}