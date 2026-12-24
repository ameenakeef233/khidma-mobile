import 'package:flutter/material.dart';

import '../models/earning_entry.dart';
import '../services/earnings_service.dart';
import 'khidma_design.dart';
import 'page_refresh.dart';
import 'service_state.dart';

class DashboardEarningsSnapshot extends StatefulWidget {
  const DashboardEarningsSnapshot({
    super.key,
    this.service,
    required this.onOpen,
  });
  final EarningsService? service;
  final VoidCallback onOpen;
  @override
  State<DashboardEarningsSnapshot> createState() =>
      _DashboardEarningsSnapshotState();
}

class _DashboardEarningsSnapshotState extends State<DashboardEarningsSnapshot> {
  late final service = widget.service ?? EarningsService();
  @override
  Widget build(
    BuildContext context,
  ) => RecoverableStreamBuilder<EarningsDashboard>(
    createStream: service.watchDashboard,
    errorMessage:
        'Your earnings could not be loaded. Check your connection and retry.',
    builder: (context, snapshot) {
      if (!snapshot.hasData)
        return const RefreshContent(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          ),
        );
      final data = snapshot.data!;
      Widget metric(String label, double amount) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: context.khidma.mutedInk,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'RM ${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 23,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: context.khidma.ink,
            ),
          ),
        ],
      );
      return Container(
        padding: KhidmaLayout.cardPadding,
        decoration: BoxDecoration(
          color: context.khidma.card,
          borderRadius: KhidmaLayout.cardRadius,
          border: Border.all(
            color: context.khidma.mutedInk.withValues(alpha: .12),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Earnings snapshot', style: KhidmaLayout.sectionTitle),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, constraints) {
                final total = metric(
                  'Total earned',
                  data.amount('total_earned'),
                );
                final available = metric(
                  'Available to withdraw',
                  data.available,
                );
                if (constraints.maxWidth < 280 ||
                    MediaQuery.textScalerOf(context).scale(14) > 20) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [total, const Divider(height: 28), available],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: total),
                    const SizedBox(width: 16),
                    Expanded(child: available),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: widget.onOpen,
              icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
              style: OutlinedButton.styleFrom(
                textStyle: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              label: const Text('View earnings'),
            ),
          ],
        ),
      );
    },
  );
}
