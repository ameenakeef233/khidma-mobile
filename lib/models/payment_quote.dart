class PaymentLine {
  const PaymentLine(this.label, this.amount);
  final String label;
  final double amount;
}

/// Amounts shown for review are rounded to the same cents sent to the gateway.
class PaymentQuote {
  const PaymentQuote({
    required this.reference,
    required this.title,
    required this.lines,
    this.details = const {},
    this.method = 'Online banking · ToyyibPay',
    this.note =
        'Your payment status updates after the payment provider confirms it.',
  });
  final String reference;
  final String title;
  final List<PaymentLine> lines;
  final Map<String, String> details;
  final String method;
  final String note;

  double get total =>
      lines.fold<int>(0, (sum, line) => sum + (line.amount * 100).round()) /
      100;
  bool get valid =>
      lines.isNotEmpty &&
      lines.every((line) => line.amount.isFinite && line.amount >= 0);
}
