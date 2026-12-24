import 'destination_remark.dart';

import 'package:flutter/material.dart';

import '../models/selected_location.dart';
import 'khidma_design.dart';

class SoloRideReview extends StatelessWidget {
  const SoloRideReview({
    super.key,
    required this.pickup,
    required this.destination,
    required this.distanceKm,
    required this.fare,
    required this.pickupTime,
    this.remarkController,
    this.canConfirm = true,
  });
  final SelectedLocation pickup, destination;
  final double distanceKm, fare;
  final String pickupTime;
  final TextEditingController? remarkController;
  final bool canConfirm;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .85,
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Review your private ride',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            'Check your route before we look for a driver.',
            style: TextStyle(color: context.khidma.mutedInk),
          ),
          const SizedBox(height: 24),
          _Stop(icon: Icons.trip_origin, label: 'Pickup', location: pickup),
          const SizedBox(height: 16),
          _Stop(
            icon: Icons.location_on_outlined,
            label: 'Destination',
            location: destination,
          ),
          if (remarkController != null) ...[
            const SizedBox(height: 12),
            DestinationRemarkField(controller: remarkController!),
          ],
          const SizedBox(height: 24),
          Text(
            'Pickup time · $pickupTime',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            '${distanceKm.toStringAsFixed(1)} km · Estimated fare',
            style: TextStyle(color: context.khidma.mutedInk),
          ),
          Text(
            'RM ${fare.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 32,
              color: context.khidma.accent,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: canConfirm ? () => Navigator.pop(context, true) : null,
            icon: const Icon(Icons.local_taxi_outlined),
            label: Text(
              canConfirm ? 'Confirm & find driver' : 'No drivers online',
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Edit trip'),
          ),
        ],
      ),
    ),
  );
}

class _Stop extends StatelessWidget {
  const _Stop({
    required this.icon,
    required this.label,
    required this.location,
  });
  final IconData icon;
  final String label;
  final SelectedLocation location;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: context.khidma.accent),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(color: context.khidma.mutedInk, fontSize: 12),
            ),
            Text(
              location.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (location.address.isNotEmpty &&
                location.address != location.name)
              Text(
                location.address,
                style: TextStyle(color: context.khidma.mutedInk, fontSize: 12),
              ),
          ],
        ),
      ),
    ],
  );
}
