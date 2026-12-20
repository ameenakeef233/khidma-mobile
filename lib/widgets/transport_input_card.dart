import 'package:flutter/material.dart';

import 'khidma_design.dart';

class TransportInputCard extends StatelessWidget {
  const TransportInputCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.khidma.card,
      borderRadius: KhidmaLayout.smallRadius,
      child: InkWell(
        onTap: () {},
        borderRadius: KhidmaLayout.smallRadius,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: const BoxDecoration(
            borderRadius: KhidmaLayout.smallRadius,
            boxShadow: KhidmaLayout.cardShadow,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: context.khidma.softGreen,
                  borderRadius: KhidmaLayout.smallRadius,
                ),
                child: Icon(icon, color: context.khidma.primary, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: context.khidma.mutedInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      value,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: context.khidma.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: context.khidma.mutedInk),
            ],
          ),
        ),
      ),
    );
  }
}
