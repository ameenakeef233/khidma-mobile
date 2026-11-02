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
      color: KhidmaColors.card,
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
                decoration: const BoxDecoration(
                  color: KhidmaColors.softGreen,
                  borderRadius: KhidmaLayout.smallRadius,
                ),
                child: Icon(icon, color: KhidmaColors.primary, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: KhidmaColors.mutedInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      value,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: KhidmaColors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: KhidmaColors.mutedInk,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
