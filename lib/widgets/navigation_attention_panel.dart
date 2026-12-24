import 'package:flutter/material.dart';

import '../pages/community_page.dart';
import '../pages/earnings_detail_page.dart';
import '../pages/my_activity_page.dart';
import '../pages/notifications_page.dart';
import '../services/navigation_attention_service.dart';
import 'attention_badge.dart';
import 'khidma_design.dart';

/// The tab dot and these shortcuts always use the same server snapshot.
class NavigationAttentionPanel extends StatelessWidget {
  const NavigationAttentionPanel({
    super.key,
    required this.attention,
    required this.tab,
    required this.driver,
    this.onOpen,
  });
  final NavigationAttention attention;
  final int tab;
  final bool driver;
  final ValueChanged<AttentionReason>? onOpen;

  void _open(BuildContext context, AttentionReason reason) {
    if (onOpen != null) {
      onOpen!(reason);
      return;
    }
    final Widget page = switch (reason.kind) {
      'rides' => const MyActivityPage(initialTab: 0),
      'carpool' => const MyActivityPage(initialTab: 1),
      'delivery' => const MyActivityPage(initialTab: 2),
      'receipts' => const MarketplacePurchasesPage(),
      'notices' => NotificationsPage(isDriver: driver),
      'withdrawals' => const EarningsDetailPage(initialTab: 1),
      _ => CommunityPage(initialUnreadOnly: reason.kind != 'invites'),
    };
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _choose(
    BuildContext context,
    List<AttentionReason> reasons,
  ) async {
    if (reasons.length == 1) {
      _open(context, reasons.single);
      return;
    }
    final selected = await showModalBottomSheet<AttentionReason>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Needs attention', style: KhidmaLayout.sectionTitle),
                const SizedBox(height: 12),
                for (final reason in reasons)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: AttentionBadge(
                      count: reason.count,
                      child: const Icon(Icons.circle_outlined, size: 22),
                    ),
                    title: Text(reason.label),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pop(context, reason),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (selected != null && context.mounted) _open(context, selected);
  }

  @override
  Widget build(BuildContext context) {
    final reasons = attention.reasonsAt(tab, driver: driver);
    if (reasons.isEmpty) return const SizedBox.shrink();
    final total = reasons.fold<int>(0, (sum, reason) => sum + reason.count);
    return Material(
      color: context.khidma.card,
      child: InkWell(
        onTap: () => _choose(context, reasons),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
          child: Row(
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 19,
                color: Colors.red.shade700,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  reasons.length == 1
                      ? '$total ${reasons.single.label}'
                      : 'Updates need your attention',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.khidma.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'View',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: context.khidma.accent,
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
