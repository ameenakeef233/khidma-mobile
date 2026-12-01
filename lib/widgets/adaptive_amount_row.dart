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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final direction = Directionality.of(context);
      final scaler = MediaQuery.textScalerOf(context);
      double width(String text, TextStyle? style) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: style ?? DefaultTextStyle.of(context).style,
          ),
          textDirection: direction,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        return painter.width;
      }

      final textFits =
          width(label, labelStyle) +
              width(amount, amountStyle) +
              gap +
              (leading == null ? 0 : 36) <=
          constraints.maxWidth;
      final amountText = Text(
        amount,
        style: amountStyle,
        textAlign: TextAlign.end,
      );
      if (!textFits) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (leading != null) ...[leading!, SizedBox(width: gap)],
                Expanded(child: Text(label, style: labelStyle)),
              ],
            ),
            SizedBox(height: gap / 2),
            amountText,
          ],
        );
      }
      return Row(
        children: [
          if (leading != null) ...[leading!, SizedBox(width: gap)],
          Flexible(child: Text(label, style: labelStyle)),
          SizedBox(width: gap),
          const Spacer(),
          amountText,
        ],
      );
    },
  );
}
