import 'package:flutter/material.dart';

import 'khidma_design.dart';
import 'adaptive_amount_row.dart';

class CarpoolFareCard extends StatelessWidget {
  const CarpoolFareCard({
    super.key,
    required this.total,
    required this.perSeat,
    required this.seats,
    this.loading = false,
    this.error,
    this.hint,
  });

  final double? total;
  final double? perSeat;
  final int seats;
  final bool loading;
  final String? error;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final ready = total != null && perSeat != null && seats > 0;
    final joined = seats > 1 ? seats ~/ 2 : 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.khidma.card,
        borderRadius: BorderRadius.circular(20),
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Fare (set automatically)',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 16,
              color: context.khidma.ink,
            ),
          ),
          const SizedBox(height: 12),
          if (loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(8),
                child: CircularProgressIndicator(),
              ),
            )
          else if (error != null)
            Text(error!, style: TextStyle(color: Colors.red.shade700))
          else if (!ready)
            Text(
              hint ?? 'Select pickup and destination to calculate the fare.',
              style: TextStyle(color: context.khidma.mutedInk),
            )
          else ...[
            AdaptiveAmountRow(
              label: 'Per passenger',
              amount: 'RM ${perSeat!.toStringAsFixed(2)}',
              amountStyle: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: context.khidma.primary,
              ),
            ),
            const Divider(height: 20),
            AdaptiveAmountRow(
              label: 'Trip total (full)',
              amount: 'RM ${total!.toStringAsFixed(2)}',
              labelStyle: const TextStyle(fontWeight: FontWeight.w800),
              amountStyle: const TextStyle(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E5),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 20,
                    color: Colors.orange,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'You are paid only for the seats that are filled by '
                      'departure.'
                      '${joined > 0 ? ' Example: if you offer $seats seats and only $joined join, you receive $joined × RM ${perSeat!.toStringAsFixed(2)} = RM ${(perSeat! * joined).toStringAsFixed(2)}, not the full RM ${total!.toStringAsFixed(2)}.' : ''}',
                      style: const TextStyle(fontSize: 12.5, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
