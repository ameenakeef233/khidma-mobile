import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/payment_quote.dart';
import '../services/payment_service.dart';
import '../widgets/khidma_design.dart';

Future<bool> reviewPayment(
  BuildContext context, {
  required Future<PaymentQuote> Function() loadQuote,
  required Future<void> Function(PaymentQuote) onConfirm,
  String confirmLabel = 'Confirm & pay',
}) async =>
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentReviewPage(
          loadQuote: loadQuote,
          onConfirm: onConfirm,
          confirmLabel: confirmLabel,
        ),
      ),
    ) ??
    false;

Future<void> openPaymentUrl(String url) async {
  if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
    throw const PaymentException(
      'Unable to open the payment link. Please try again.',
    );
  }
}

class PaymentReviewPage extends StatefulWidget {
  const PaymentReviewPage({
    super.key,
    required this.loadQuote,
    required this.onConfirm,
    this.confirmLabel = 'Confirm & pay',
  });
  final Future<PaymentQuote> Function() loadQuote;
  final Future<void> Function(PaymentQuote) onConfirm;
  final String confirmLabel;

  @override
  State<PaymentReviewPage> createState() => _PaymentReviewPageState();
}

class _PaymentReviewPageState extends State<PaymentReviewPage> {
  PaymentQuote? _quote;
  String? _error;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _quote = null;
    });
    try {
      final quote = await widget.loadQuote();
      if (!quote.valid) {
        throw const PaymentException('Invalid payment details.');
      }
      if (mounted) setState(() => _quote = quote);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is PaymentException
              ? error.message
              : 'Unable to load payment details. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirm() async {
    final quote = _quote;
    if (quote == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onConfirm(quote);
      if (mounted) {
        setState(() => _busy = false);
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is PaymentException
              ? error.message
              : 'Unable to continue. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final quote = _quote;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: context.khidma.background,
        appBar: AppBar(title: const Text('Review payment')),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (quote != null) ...[
                      Text(
                        quote.title,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Check the details and total before you confirm.',
                      ),
                      const SizedBox(height: 20),
                      KhidmaMenuCard(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final detail in quote.details.entries) ...[
                                Text(
                                  detail.key,
                                  style: TextStyle(
                                    color: context.khidma.mutedInk,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(detail.value),
                                const SizedBox(height: 12),
                              ],
                              for (final line in quote.lines)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: Text(line.label)),
                                      const SizedBox(width: 12),
                                      Text(
                                        'RM ${line.amount.toStringAsFixed(2)}',
                                      ),
                                    ],
                                  ),
                                ),
                              const Divider(height: 28),
                              const Text(
                                'Total to pay',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                'RM ${quote.total.toStringAsFixed(2)}',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 16),
                              Text(quote.method),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        quote.note,
                        style: TextStyle(
                          color: context.khidma.mutedInk,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (_error != null) ...[
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (quote != null)
                      FilledButton.icon(
                        onPressed: _busy ? null : _confirm,
                        icon: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline),
                        label: Text(
                          _busy ? 'Preparing payment…' : widget.confirmLabel,
                        ),
                      )
                    else
                      OutlinedButton(
                        onPressed: _load,
                        child: const Text('Try again'),
                      ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.pop(context, false),
                      child: const Text('Back'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
