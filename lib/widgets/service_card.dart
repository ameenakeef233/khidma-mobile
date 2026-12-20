import 'package:flutter/material.dart';

import 'khidma_design.dart';

class ServiceCard extends StatelessWidget {
  const ServiceCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.onTap,
    this.prominent = false,
  });

  final String title;
  final String description;
  final IconData icon;
  final VoidCallback onTap;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final foreground = prominent ? Colors.white : context.khidma.ink;
    final subdued = prominent ? Colors.white70 : context.khidma.mutedInk;
    return Material(
      color: prominent ? context.khidma.actionSurface : context.khidma.card,
      borderRadius: KhidmaLayout.cardRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: KhidmaLayout.cardRadius,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: KhidmaLayout.cardRadius,
            boxShadow: prominent ? null : KhidmaLayout.cardShadow,
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: prominent
                      ? Colors.white.withValues(alpha: 0.16)
                      : context.khidma.softGreen,
                  borderRadius: KhidmaLayout.smallRadius,
                ),
                child: Icon(
                  icon,
                  color: prominent ? Colors.white : context.khidma.primary,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: subdued),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_rounded,
                color: prominent ? Colors.white : context.khidma.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
