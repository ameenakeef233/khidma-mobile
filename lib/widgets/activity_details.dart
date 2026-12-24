import 'package:flutter/material.dart';

import 'khidma_design.dart';
import 'activity_status.dart';
import '../pages/public_profile_page.dart';
import 'trip_ui.dart' show PersonChip;
import 'trip_ui.dart' show fmtDateTime, statusColorOf;
export 'activity_status.dart';

class ActivityDetailBody extends StatelessWidget {
  const ActivityDetailBody({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(
    key: const PageStorageKey('activity-detail'),
    padding: KhidmaLayout.pagePadding,
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    children: children,
  );
}

class ActivitySummaryCard extends StatelessWidget {
  const ActivitySummaryCard({
    super.key,
    required this.service,
    required this.id,
    required this.status,
    required this.date,
    this.paymentStatus,
    this.title,
    this.dealMethod,
  });
  final String service, id, status;
  final DateTime date;
  final String? paymentStatus, title, dealMethod;
  @override
  Widget build(BuildContext context) {
    final label = activityStatusLabel(
      status,
      marketplace: service == 'Marketplace',
      dealMethod: dealMethod,
      paymentStatus: paymentStatus,
    );
    final color = statusColorOf(
      service == 'Marketplace' && label == 'Confirmed' ? 'paid' : status,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                service,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.6,
                  color: context.khidma.ink,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${fmtDateTime(date)}\nReference #${id.substring(0, id.length < 8 ? id.length : 8).toUpperCase()}',
            style: TextStyle(
              fontSize: 12,
              color: context.khidma.mutedInk,
              height: 1.7,
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact counterparty identity, shared by the service detail screens.
class ActivityPersonHeader extends StatelessWidget {
  const ActivityPersonHeader({
    super.key,
    required this.userId,
    required this.subtitle,
    this.reputationRole = 'driver',
    this.emptyLabel = 'Finding a driver…',
  });
  final String? userId;
  final String subtitle, reputationRole, emptyLabel;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: KhidmaLayout.smallRadius,
        onTap: userId == null
            ? null
            : () => openPublicProfile(context, userId!),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: userId == null
              ? Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: context.khidma.softGreen,
                      child: Icon(
                        Icons.person_search_outlined,
                        color: context.khidma.accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        emptyLabel,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: context.khidma.mutedInk,
                        ),
                      ),
                    ),
                  ],
                )
              : PersonChip(
                  userId: userId!,
                  radius: 22,
                  subtitle: subtitle,
                  reputationRole: reputationRole,
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: context.khidma.mutedInk,
                  ),
                ),
        ),
      ),
    ),
  );
}

class ActivitySection extends StatelessWidget {
  const ActivitySection({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.padding = const EdgeInsets.fromLTRB(18, 0, 18, 18),
  });
  final String title;
  final IconData? icon;
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 20),
    decoration: BoxDecoration(
      color: context.khidma.card,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: context.khidma.mutedInk.withValues(alpha: .12)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: context.khidma.mutedInk),
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: context.khidma.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(padding: padding, child: child),
      ],
    ),
  );
}

class ActivityFacts extends StatelessWidget {
  const ActivityFacts({super.key, required this.rows});
  final List<({String label, String value})> rows;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, row) in rows.indexed) ...[
        if (i > 0) const Divider(height: 28),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Text(
                row.label,
                style: TextStyle(
                  color: context.khidma.mutedInk,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 3,
              child: Text(
                row.value,
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: context.khidma.ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ],
    ],
  );
}

class ActivityPaymentCard extends StatelessWidget {
  const ActivityPaymentCard({
    super.key,
    required this.amount,
    this.status,
    this.method,
    this.label = 'Total',
    this.note,
    this.attachment,
    this.breakdown = const [],
    this.flat = false,
  });
  final double amount;
  final bool flat;
  final String? status, method, note;
  final String label;
  final Widget? attachment;
  final List<({String label, String value})> breakdown;
  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (breakdown.isNotEmpty) ...[
          ActivityFacts(rows: breakdown),
          const Divider(height: 28),
        ],
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            Text(
              label,
              style: TextStyle(color: context.khidma.mutedInk, fontSize: 14),
            ),
            Text(
              'RM ${amount.toStringAsFixed(2)}',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -.7,
                color: context.khidma.ink,
              ),
            ),
          ],
        ),
        if (status != null || method != null) ...[
          const SizedBox(height: 14),
          ActivityFacts(
            rows: [
              if (status != null)
                (
                  label: flat ? 'Payment' : 'Status',
                  value: activityPaymentLabel(status),
                ),
              if (method != null) (label: 'Method', value: method!),
            ],
          ),
        ],
        if (attachment != null) ...[const SizedBox(height: 16), attachment!],
        if (note != null) ...[
          const SizedBox(height: 14),
          Text(
            note!,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: context.khidma.mutedInk,
            ),
          ),
        ],
      ],
    );
    return flat
        ? content
        : ActivitySection(
            title: 'Payment',
            icon: Icons.receipt_long_outlined,
            child: content,
          );
  }
}
