import 'package:flutter/material.dart';

import '../services/earnings_service.dart';
import '../widgets/khidma_design.dart';

class EarningsDetailPage extends StatefulWidget {
  const EarningsDetailPage({super.key});

  @override
  State<EarningsDetailPage> createState() => _EarningsDetailPageState();
}

class _EarningsDetailPageState extends State<EarningsDetailPage> {
  final _earningsService = EarningsService();
  late Future<EarningsBreakdown> _future;

  @override
  void initState() {
    super.initState();
    _future = _earningsService.getEarningsBreakdown();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Earnings Breakdown')),
      body: FutureBuilder<EarningsBreakdown>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final breakdown = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: KhidmaColors.primary,
                  borderRadius: KhidmaLayout.cardRadius,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total Earned',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'RM ${breakdown.total.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _SourceTile(
                icon: Icons.directions_car_outlined,
                label: 'Solo Transport',
                amount: breakdown.transport,
              ),
              _SourceTile(
                icon: Icons.people_alt_outlined,
                label: 'Carpool',
                amount: breakdown.carpool,
              ),
              _SourceTile(
                icon: Icons.delivery_dining_outlined,
                label: 'Delivery',
                amount: breakdown.delivery,
              ),
              _SourceTile(
                icon: Icons.storefront_outlined,
                label: 'Marketplace (Jualan)',
                amount: breakdown.marketplace,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.icon,
    required this.label,
    required this.amount,
  });

  final IconData icon;
  final String label;
  final double amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KhidmaColors.card,
        borderRadius: KhidmaLayout.smallRadius,
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: Row(
        children: [
          Icon(icon, color: KhidmaColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          Text(
            'RM ${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: KhidmaColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}