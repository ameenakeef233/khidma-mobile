import 'package:flutter/material.dart';

import 'khidma_design.dart';

class MeetupPaymentNotice extends StatelessWidget {
  const MeetupPaymentNotice({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: KhidmaColors.softGreen,
      borderRadius: KhidmaLayout.smallRadius,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.handshake_outlined, color: KhidmaColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Pay directly to the seller',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: KhidmaColors.primary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Online payment is not available for meetup orders. Arrange payment directly with the seller.',
                style: TextStyle(fontSize: 12, color: KhidmaColors.mutedInk),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
