import 'package:flutter/material.dart';

import '../services/pending_payment_service.dart';
import '../services/navigation_attention_service.dart';
import '../services/social_service.dart';

class AttentionBadge extends StatelessWidget {
  const AttentionBadge({super.key, required this.count, required this.child});
  final int count;
  final Widget child;
  @override
  Widget build(BuildContext context) => Badge.count(
    count: count,
    isLabelVisible: count > 0,
    backgroundColor: Colors.red.shade700,
    textColor: Colors.white,
    child: child,
  );
}

class PaymentDueIndicator extends StatelessWidget {
  const PaymentDueIndicator({super.key});
  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Payment pending',
    child: Semantics(
      label: 'Payment pending',
      child: const Icon(Icons.error_rounded, size: 18, color: Colors.red),
    ),
  );
}

class SocialAttentionBadge extends StatefulWidget {
  const SocialAttentionBadge({super.key, required this.child});
  final Widget child;
  @override
  State<SocialAttentionBadge> createState() => _SocialAttentionBadgeState();
}

class _SocialAttentionBadgeState extends State<SocialAttentionBadge> {
  late final s = SocialService();
  late final stream = s.updates.watch(s.attentionCount);
  @override
  Widget build(BuildContext context) => StreamBuilder<int>(
    stream: stream,
    builder: (context, snapshot) =>
        AttentionBadge(count: snapshot.data ?? 0, child: widget.child),
  );
}

class PendingPaymentsBuilder extends StatefulWidget {
  const PendingPaymentsBuilder({super.key, required this.builder, this.stream});
  final Widget Function(BuildContext, PendingPayments) builder;
  final Stream<PendingPayments>? stream;
  @override
  State<PendingPaymentsBuilder> createState() => _PendingPaymentsBuilderState();
}

class _PendingPaymentsBuilderState extends State<PendingPaymentsBuilder> {
  late final _stream = widget.stream ?? _watch();
  Stream<PendingPayments> _watch() async* {
    yield* PendingPaymentService().watch();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<PendingPayments>(
    stream: _stream,
    builder: (context, snapshot) =>
        widget.builder(context, snapshot.data ?? const PendingPayments()),
  );
}

/// One live source keeps pending indicators consistent across bottom tabs.
class NavigationAttentionBuilder extends StatefulWidget {
  const NavigationAttentionBuilder({
    super.key,
    required this.builder,
    this.stream,
    this.enabled = true,
  });
  final Widget Function(BuildContext, NavigationAttention) builder;
  final Stream<NavigationAttention>? stream;
  final bool enabled;
  @override
  State<NavigationAttentionBuilder> createState() =>
      _NavigationAttentionBuilderState();
}

class _NavigationAttentionBuilderState
    extends State<NavigationAttentionBuilder> {
  late final stream =
      widget.stream ??
      (widget.enabled ? NavigationAttentionService().watch() : null);
  @override
  Widget build(BuildContext context) => StreamBuilder<NavigationAttention>(
    stream: stream,
    builder: (context, snapshot) => widget.builder(
      context,
      snapshot.hasError
          ? const NavigationAttention()
          : snapshot.data ?? const NavigationAttention(),
    ),
  );
}
