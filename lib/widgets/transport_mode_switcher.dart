import 'package:flutter/material.dart';

import 'khidma_design.dart';

enum TransportMode { carpool, solo }

class TransportModeSwitcher extends StatelessWidget {
  const TransportModeSwitcher({
    super.key,
    required this.selectedMode,
    required this.onSelected,
  });

  final TransportMode selectedMode;
  final ValueChanged<TransportMode> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.khidma.softGreen,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeOption(
              label: 'CARPOOL',
              isSelected: selectedMode == TransportMode.carpool,
              onTap: () => onSelected(TransportMode.carpool),
            ),
          ),
          Expanded(
            child: _ModeOption(
              label: 'PRIVATE RIDE',
              isSelected: selectedMode == TransportMode.solo,
              onTap: () => onSelected(TransportMode.solo),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? context.khidma.card : Colors.transparent,
      borderRadius: const BorderRadius.all(Radius.circular(11)),
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(11)),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          alignment: Alignment.center,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: isSelected
                  ? context.khidma.primary
                  : context.khidma.mutedInk,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ),
    );
  }
}
