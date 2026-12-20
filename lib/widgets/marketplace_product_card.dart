import 'package:flutter/material.dart';

import 'khidma_design.dart';

class MarketplaceProductCard extends StatelessWidget {
  const MarketplaceProductCard({
    super.key,
    required this.name,
    required this.detail,
    required this.price,
    required this.icon,
    required this.color,
    this.metadata,
    this.onTap,
  });

  final String name;
  final String detail;
  final String price;
  final IconData icon;
  final Color color;
  final String? metadata;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.khidma.card,
      borderRadius: KhidmaLayout.cardRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: KhidmaLayout.cardRadius,
        child: Container(
          decoration: const BoxDecoration(
            borderRadius: KhidmaLayout.cardRadius,
            boxShadow: KhidmaLayout.cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      icon,
                      size: 46,
                      color: context.khidma.deepGreen,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: context.khidma.ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.khidma.mutedInk,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            price,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: context.khidma.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                        if (metadata != null)
                          Text(
                            metadata!,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: context.khidma.mutedInk),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
