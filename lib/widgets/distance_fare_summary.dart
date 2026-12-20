import 'package:flutter/material.dart';

import '../services/fare_service.dart';
import 'adaptive_amount_row.dart';
import 'khidma_design.dart';

class DistanceFareSummary extends StatelessWidget {
  const DistanceFareSummary({
    super.key,
    required this.distanceKm,
    this.duration,
  });
  final double distanceKm;
  final String? duration;

  @override
  Widget build(BuildContext context) {
    final fare = FareService.estimate(distanceKm);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.khidma.softGreen,
        borderRadius: KhidmaLayout.cardRadius,
      ),
      child: AdaptiveAmountRow(
        leading: Icon(Icons.route_rounded, color: context.khidma.primary),
        label:
            'Distance: ${distanceKm.toStringAsFixed(1)} km${duration == null ? '' : ' · $duration'}',
        amount: 'RM ${fare.toStringAsFixed(2)}',
        labelStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: context.khidma.ink,
          fontWeight: FontWeight.w700,
        ),
        amountStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: context.khidma.primary,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
