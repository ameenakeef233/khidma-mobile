import 'package:flutter/material.dart';

import 'khidma_design.dart';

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

  Widget _tile(String label, String value, {bool highlight = false}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: highlight ? KhidmaColors.softGreen : const Color(0xFFF1F3F6),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(fontSize: 12, color: KhidmaColors.mutedInk)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                  color:
                      highlight ? KhidmaColors.primary : KhidmaColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = total != null && perSeat != null && seats > 0;
    final joined = seats > 1 ? seats ~/ 2 : 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Fare (set automatically)',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 16,
              color: KhidmaColors.ink,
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
              style: TextStyle(color: KhidmaColors.mutedInk),
            )
          else ...[
            Row(
              children: [
                _tile('Trip total (full)', 'RM ${total!.toStringAsFixed(2)}'),
                const SizedBox(width: 10),
                _tile(
                  'Per passenger',
                  'RM ${perSeat!.toStringAsFixed(2)}',
                  highlight: true,
                ),
              ],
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
                  const Icon(Icons.info_outline_rounded,
                      size: 20, color: Colors.orange),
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