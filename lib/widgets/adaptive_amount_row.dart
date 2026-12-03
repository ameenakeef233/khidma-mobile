import 'package:flutter/material.dart';

/// Keeps both the label and the full amount visible when space is tight.
class AdaptiveAmountRow extends StatelessWidget {
  const AdaptiveAmountRow({
    super.key,
    required this.label,
    required this.amount,
    this.labelStyle,
    this.amountStyle,
    this.leading,
    this.gap = 8,
  });

  final String label;
  final String amount;
  final TextStyle? labelStyle;
  final TextStyle? amountStyle;
  final Widget? leading;
  final double gap;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      if (leading != null) ...[leading!, SizedBox(width: gap)],
      Expanded(flex: 3, child: Text(label, style: labelStyle)),
      SizedBox(width: gap),
      Expanded(
        flex: 2,
        child: Text(amount, style: amountStyle, textAlign: TextAlign.end),
      ),
    ],
  );
}
