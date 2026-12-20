import 'package:flutter/material.dart';

import 'khidma_design.dart';

class MarketplaceSearchControls extends StatelessWidget {
  const MarketplaceSearchControls({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search campus finds',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: context.khidma.card,
              border: OutlineInputBorder(
                borderRadius: KhidmaLayout.smallRadius,
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: KhidmaLayout.smallRadius,
                borderSide: const BorderSide(color: Color(0xFFE6EAE7)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: context.khidma.softGreen,
          borderRadius: KhidmaLayout.smallRadius,
          child: InkWell(
            onTap: () {},
            borderRadius: KhidmaLayout.smallRadius,
            child: SizedBox(
              height: 56,
              width: 56,
              child: Icon(Icons.tune_rounded, color: context.khidma.primary),
            ),
          ),
        ),
      ],
    );
  }
}
