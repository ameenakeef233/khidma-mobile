import 'package:flutter/material.dart';

import 'khidma_design.dart';

class MeetupPaymentNotice extends StatelessWidget {
  const MeetupPaymentNotice({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: context.khidma.softGreen,
      borderRadius: KhidmaLayout.smallRadius,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.handshake_outlined, color: context.khidma.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pay directly to the seller',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: context.khidma.primary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Online payment is not available for meetup orders. Arrange payment directly with the seller.',
                style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
