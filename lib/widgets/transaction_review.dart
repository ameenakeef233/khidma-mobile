import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/social_service.dart';
import '../models/marketplace_order.dart';
import '../models/shared_resource.dart';
import '../pages/campus_resource_page.dart';
import 'campus_ui.dart';
import 'khidma_design.dart';

String ratingLabel(Map? reputation) {
  final count = (reputation?['review_count'] as num?)?.toInt() ?? 0;
  return count == 0
      ? 'No reviews yet'
      : '${(reputation!['rating'] as num).toStringAsFixed(1)} · $count ${count == 1 ? 'review' : 'reviews'}';
}

class ReputationLabel extends StatelessWidget {
  const ReputationLabel({super.key, required this.reputation});
  final Map? reputation;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 5,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      const Icon(Icons.star_rounded, size: 17, color: Color(0xFFB97619)),
      Text(
        ratingLabel(reputation),
        style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
      ),
    ],
  );
}

class PublicReputation extends StatefulWidget {
  const PublicReputation({super.key, required this.userId, required this.role});
  final String userId, role;
  @override
  State<PublicReputation> createState() => _PublicReputationState();
}

class _PublicReputationState extends State<PublicReputation> {
  late final s = SocialService();
  @override
  Widget build(BuildContext context) => CampusFeed<Map<String, dynamic>>(
    key: ValueKey('${widget.userId}:${widget.role}'),
    service: s.updates,
    load: () => s.ranks([widget.userId], role: widget.role),
    builder: (context, ranks) {
      final r = ranks[widget.userId] as Map?;
      if (r == null) return const SizedBox.shrink();
      return TextButton(
        onPressed: () => openCampusResource(
          context,
          SharedResource('profile', widget.userId),
        ),
        child: Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ReputationLabel(reputation: r),
            const Text('View profile'),
          ],
        ),
      );
    },
  );
}

class PurchaseFeedbackCard extends StatefulWidget {
  const PurchaseFeedbackCard({super.key, required this.order});
  final MarketplaceOrder order;
  @override
  State<PurchaseFeedbackCard> createState() => _PurchaseFeedbackCardState();
}

class _PurchaseFeedbackCardState extends State<PurchaseFeedbackCard> {
  late final s = SocialService();
  bool confirmed = false;
  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    if (o.paymentStatus != 'paid' || o.status == 'cancelled')
      return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!confirmed &&
            o.status != 'completed' &&
            (o.dealMethod != 'delivery' || o.sellerShips) &&
            s.userId == o.buyerId)
          OutlinedButton(
            onPressed: () async {
              if (await campusConfirm(
                context,
                'Confirm item received?',
                'Confirm only after this purchase has been handed over to you.',
              )) {
                final ok = await campusRun(
                  'Confirming receipt…',
                  () => s.confirmReceipt(o.id),
                );
                if (ok && mounted) setState(() => confirmed = true);
              }
            },
            child: const Text('I received this item'),
          ),
        TransactionReviewCard(
          key: ValueKey('$confirmed:${o.status}'),
          kind: 'marketplace',
          sourceId: o.id,
          service: s,
        ),
      ],
    );
  }
}

Future<bool> showTransactionReview(
  BuildContext context,
  Map<String, dynamic> transaction,
  SocialService service,
) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReviewForm(transaction: transaction, service: service),
    ) ??
    false;

class _ReviewForm extends StatefulWidget {
  const _ReviewForm({required this.transaction, required this.service});
  final Map<String, dynamic> transaction;
  final SocialService service;
  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  final feedback = TextEditingController();
  int stars = 0;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    feedback.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || stars == 0) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.service.review(
        widget.transaction['kind'],
        widget.transaction['source_id'],
        stars,
        feedback.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is PostgrestException && e.code == 'P0001'
              ? e.message
              : 'Couldn’t send your review. Your feedback is kept; try again.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Rate ${widget.transaction['name']}',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            '${widget.transaction['role']} · ${widget.transaction['title']}',
            style: TextStyle(color: context.khidma.mutedInk),
          ),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: '$i ${i == 1 ? 'star' : 'stars'}',
                  isSelected: stars >= i,
                  onPressed: busy ? null : () => setState(() => stars = i),
                  icon: Icon(
                    stars >= i
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 36,
                    color: const Color(0xFFB97619),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: feedback,
            enabled: !busy,
            maxLength: 300,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Feedback (optional)',
              hintText: 'What went well? What could be better?',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Reviews are optional. Your name, stars and feedback appear on their Community profile.',
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: context.khidma.mutedInk,
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error!, style: const TextStyle(color: Colors.red)),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: busy || stars == 0 ? null : submit,
            child: Text(busy ? 'Sending…' : 'Submit review'),
          ),
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: const Text('Not now'),
          ),
        ],
      ),
    ),
  );
}

/// The server resolves the peer and verifies completion, never the client.
class TransactionReviewCard extends StatefulWidget {
  const TransactionReviewCard({
    super.key,
    required this.kind,
    required this.sourceId,
    this.service,
  });
  final String kind, sourceId;
  final SocialService? service;
  @override
  State<TransactionReviewCard> createState() => _TransactionReviewCardState();
}

class _TransactionReviewCardState extends State<TransactionReviewCard> {
  late final service = widget.service ?? SocialService();
  late Future<Map<String, dynamic>?> future = service.reviewContext(
    widget.kind,
    widget.sourceId,
  );
  @override
  void didUpdateWidget(covariant TransactionReviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind ||
        oldWidget.sourceId != widget.sourceId) {
      future = service.reviewContext(widget.kind, widget.sourceId);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.hasError)
        return TextButton.icon(
          onPressed: () => setState(() {
            future = service.reviewContext(widget.kind, widget.sourceId);
          }),
          icon: const Icon(Icons.refresh),
          label: const Text('Retry loading review'),
        );
      final t = snapshot.data;
      if (t == null) return const SizedBox.shrink();
      final review = t['review'] as Map?;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: context.khidma.card,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                review == null ? 'How was your experience?' : 'Your review',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                review == null
                    ? 'Optional · Rate ${t['name']} as your ${t['role']}.'
                    : '${review['stars']} ★ · ${t['name']}',
              ),
              if (review != null && (review['feedback'] as String).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(review['feedback']),
                ),
              if (review == null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    if (await showTransactionReview(context, t, service) &&
                        mounted)
                      setState(() {
                        future = service.reviewContext(
                          widget.kind,
                          widget.sourceId,
                        );
                      });
                  },
                  icon: const Icon(Icons.star_outline_rounded),
                  label: const Text('Rate & give feedback'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
