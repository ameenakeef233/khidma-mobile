import '../services/navigation_attention_service.dart';
import '../widgets/attention_viewed.dart';
import '../widgets/page_refresh.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/earning_entry.dart';
import '../models/withdrawal_request.dart';
import '../services/campus_service.dart';
import '../services/earnings_service.dart';
import '../widgets/app_overlay.dart';
import '../widgets/attention_badge.dart';
import '../widgets/notifications_button.dart';
import '../widgets/khidma_design.dart';
import '../widgets/trip_ui.dart' show fmtDateTime;
import 'booking_detail_page.dart';
import 'carpool_ride_detail_page.dart';
import 'delivery_detail_page.dart';
import 'marketplace_chat_page.dart';

String _money(double amount) => 'RM ${amount.toStringAsFixed(2)}';
const _sources = {
  'transport': 'Private Ride',
  'carpool': 'Carpool',
  'delivery': 'Delivery',
  'marketplace': 'Market',
};
IconData _sourceIcon(String source) => switch (source) {
  'transport' => Icons.directions_car_outlined,
  'carpool' => Icons.groups_outlined,
  'delivery' => Icons.delivery_dining_outlined,
  _ => Icons.storefront_outlined,
};

class EarningsDetailPage extends StatefulWidget {
  const EarningsDetailPage({
    super.key,
    this.onOpenProfile,
    this.service,
    this.attentionService,
    this.initialTab = 0,
  });
  final VoidCallback? onOpenProfile;
  final EarningsService? service;
  final NavigationAttentionService? attentionService;
  final int initialTab;
  @override
  State<EarningsDetailPage> createState() => _EarningsDetailPageState();
}

class _EarningsDetailPageState extends State<EarningsDetailPage> {
  late final _service = widget.service ?? EarningsService();
  int _streamGeneration = 0;
  final _latest = ValueNotifier<EarningsDashboard?>(null);
  String? _source;
  bool _busy = false, _loadingMore = false;
  final List<EarningEntry> _older = [];
  bool? _more;

  @override
  void dispose() {
    _latest.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {
    _older.clear();
    _more = null;
    _streamGeneration++;
  });

  Future<void> _withdraw(EarningsDashboard data) async {
    if (_busy) return;
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          _WithdrawalForm(available: data.available, service: _service),
    );
    if (submitted == true && mounted) {
      _refresh();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Withdrawal submitted for admin review.')),
      );
    }
  }

  Future<void> _cancel(WithdrawalRequest request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel withdrawal?'),
        content: Text(
          '${_money(request.amount)} will return to your available balance.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep request'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel withdrawal'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.cancelWithdrawal(request.id);
      if (mounted) _refresh();
    } on EarningsException catch (e) {
      if (mounted) await AppOverlay.error('Unable to cancel', e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadMore(EarningsDashboard data) async {
    if (_loadingMore) return;
    final source = _source;
    setState(() => _loadingMore = true);
    try {
      final page = await _service.getDashboard(
        offset: data.entries.length + _older.length,
        source: source,
      );
      if (mounted && source == _source) {
        setState(() {
          _older.addAll(page.entries);
          _more = page.hasMore;
        });
      }
    } on EarningsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _showSheet(Widget child) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => child,
  );

  void _balanceDetails(EarningsDashboard data) => _showSheet(
    ValueListenableBuilder<EarningsDashboard?>(
      valueListenable: _latest,
      builder: (_, current, _) => _balanceContent(current ?? data),
    ),
  );
  Widget _balanceContent(EarningsDashboard data) => _SheetContent(
    title: 'Balance breakdown',
    children: [
      _SheetAmount(label: 'Available to withdraw', amount: data.available),
      const SizedBox(height: 20),
      _Surface(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          child: Column(
            children: [
              _DetailRow(
                'ToyyibPay received',
                _money(data.amount('online_received')),
              ),
              _DetailRow(
                'Pending review',
                _money(data.amount('pending_withdrawals')),
              ),
              _DetailRow(
                'Approved · awaiting transfer',
                _money(data.amount('approved_withdrawals')),
              ),
              _DetailRow(
                'Total withdrawn',
                _money(data.amount('total_withdrawn')),
              ),
              const Divider(height: 1),
              _DetailRow('Cash received', _money(data.amount('cash_received'))),
              _DetailRow(
                'Item reimbursements',
                _money(data.amount('reimbursements')),
              ),
              if (data.amount('unverified_received') > 0)
                _DetailRow(
                  'Payments with no method recorded',
                  _money(data.amount('unverified_received')),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      const _Note(
        'ToyyibPay means payments received through KHIDMA. Cash is already with you. Reimbursements repay item purchases and are separate from earnings.',
      ),
      if (data.amount('unverified_received') > 0) ...[
        const SizedBox(height: 10),
        const _Note(
          'Some older payments have no recorded payment method. They are shown for reference and are not included in the amount you can withdraw.',
        ),
      ],
      const SizedBox(height: 28),
      const _SectionTitle('Income by source'),
      const SizedBox(height: 12),
      _Surface(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          child: Column(
            children: [
              for (final source in _sources.entries)
                _DetailRow(
                  source.value,
                  _money((data.sources[source.key] as num?)?.toDouble() ?? 0),
                  icon: _sourceIcon(source.key),
                ),
            ],
          ),
        ),
      ),
    ],
  );

  void _detail(EarningEntry entry) => _showSheet(
    _SheetContent(
      title: 'Transaction details',
      children: [
        _SheetAmount(label: entry.title, amount: entry.amount),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: _Pill(
            entry.paymentMethod == 'toyyibpay'
                ? 'ToyyibPay payment'
                : entry.paymentMethod == 'cash'
                ? 'Cash received'
                : 'Payment method not recorded',
          ),
        ),
        const SizedBox(height: 24),
        _Surface(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: Column(
              children: [
                _DetailRow('Customer', entry.customer),
                _DetailRow('Date', fmtDateTime(entry.date)),
                if (entry.pickup != null) _DetailRow('Pickup', entry.pickup!),
                if (entry.destination != null)
                  _DetailRow('Destination', entry.destination!),
                const Divider(height: 1),
                _DetailRow('Earnings', _money(entry.earned)),
                if (entry.reimbursement > 0)
                  _DetailRow(
                    'Item cost reimbursement',
                    _money(entry.reimbursement),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        const _ReferenceLabel('Trip / order reference'),
        SelectableText(
          entry.sourceId,
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
        if (entry.relatedOrderId != null) ...[
          const SizedBox(height: 14),
          const _ReferenceLabel('Related marketplace order'),
          SelectableText(
            entry.relatedOrderId!,
            style: const TextStyle(fontSize: 13, height: 1.5),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () {
            Navigator.pop(context);
            _openSource(entry);
          },
          icon: const Icon(Icons.arrow_outward_rounded, size: 18),
          label: const Text('Open trip / order'),
        ),
      ],
    ),
  );

  void _withdrawalDetails(WithdrawalRequest request) => _showSheet(
    ValueListenableBuilder<EarningsDashboard?>(
      valueListenable: _latest,
      builder: (_, current, _) => _withdrawalContent(
        current?.withdrawals.where((w) => w.id == request.id).firstOrNull ??
            request,
      ),
    ),
  );
  Widget _withdrawalContent(WithdrawalRequest request) => _SheetContent(
    title: 'Withdrawal details',
    children: [
      _SheetAmount(label: request.bankName, amount: request.amount),
      const SizedBox(height: 12),
      Align(alignment: Alignment.centerLeft, child: _WithdrawalStatus(request)),
      const SizedBox(height: 24),
      _Surface(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          child: Column(
            children: [
              _DetailRow('Account', request.maskedAccount),
              _DetailRow('Account holder', request.accountHolderName),
              const Divider(height: 1),
              _DetailRow('Requested', fmtDateTime(request.createdAt)),
              if (request.approvedAt != null)
                _DetailRow('Approved', fmtDateTime(request.approvedAt!)),
              if (request.processedAt != null)
                _DetailRow('Paid', fmtDateTime(request.processedAt!)),
            ],
          ),
        ),
      ),
      if (request.payoutReference != null) ...[
        const SizedBox(height: 18),
        const _ReferenceLabel('Transfer reference'),
        SelectableText(
          request.payoutReference!,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ],
      if (request.reviewNote?.isNotEmpty == true) ...[
        const SizedBox(height: 18),
        const _ReferenceLabel('Admin note'),
        Text(request.reviewNote!, style: const TextStyle(height: 1.5)),
      ],
      const SizedBox(height: 18),
      const _ReferenceLabel('Request reference'),
      SelectableText(
        request.id,
        style: const TextStyle(fontSize: 13, height: 1.5),
      ),
      const SizedBox(height: 24),
      if (request.status == 'pending')
        OutlinedButton(
          onPressed: _busy
              ? null
              : () {
                  Navigator.pop(context);
                  _cancel(request);
                },
          child: const Text('Cancel request'),
        ),
    ],
  );

  void _openSource(EarningEntry entry) {
    final Widget page = switch (entry.sourceType) {
      'transport' => BookingDetailPage(
        bookingId: entry.referenceId,
        isDriver: true,
      ),
      'carpool' => CarpoolRideDetailPage(rideId: entry.referenceId),
      'delivery' => DeliveryDetailPage(requestId: entry.referenceId),
      _ => MarketplaceChatPage(
        orderId: entry.referenceId,
        otherPartyName: entry.customer,
      ),
    };
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    initialIndex: widget.initialTab,
    child: Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Earnings'),
        actions: const [NotificationsButton(isDriver: true)],
        bottom: TabBar(
          indicatorColor: context.khidma.accent,
          dividerColor: Colors.transparent,
          labelColor: context.khidma.ink,
          unselectedLabelColor: context.khidma.mutedInk,
          tabs: [
            const Tab(text: 'Income'),
            Tab(
              child: NavigationAttentionBuilder(
                enabled: CampusService.enabled,
                stream: widget.attentionService?.watch(),
                builder: (_, attention) => AttentionBadge(
                  count: attention.count('withdrawals'),
                  child: const Text('Withdrawals'),
                ),
              ),
            ),
          ],
        ),
      ),
      body: PageRefresh(
        child: RefreshStreamBuilder<EarningsDashboard>(
          streamKey: _streamGeneration,
          createStream: () => _service.watchDashboard(source: _source),
          builder: (context, snapshot) {
            if (snapshot.hasError && !snapshot.hasData) {
              return RefreshContent(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        color: context.khidma.mutedInk,
                        size: 32,
                      ),
                      const SizedBox(height: 12),
                      const Text('Unable to load earnings.'),
                      TextButton(
                        onPressed: _refresh,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final data = snapshot.data;
            if (data == null) {
              return RefreshContent(
                child: const Center(child: CircularProgressIndicator()),
              );
            }
            final pending = data.withdrawals
                .where((w) => {'pending', 'approved'}.contains(w.status))
                .length;
            if (_latest.value != data) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _latest.value = data;
                }
              });
            }
            final entries = {
              for (final entry in [...data.entries, ..._older]) entry.id: entry,
            }.values.toList();
            return TabBarView(
              children: [
                ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                  children: [
                    if (snapshot.hasError)
                      TextButton(
                        onPressed: _refresh,
                        child: const Text('Live update interrupted. Retry'),
                      ),
                    _WalletCard(
                      available: data.available,
                      onWithdraw: data.available > 0 && !_busy
                          ? () => _withdraw(data)
                          : null,
                    ),
                    const SizedBox(height: 14),
                    _Surface(
                      child: Semantics(
                        button: true,
                        label: 'View balance breakdown',
                        child: InkWell(
                          onTap: () => _balanceDetails(data),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _PairedAmounts(
                                    firstLabel: 'Total earned',
                                    firstAmount: data.amount('total_earned'),
                                    secondLabel: 'Total withdrawn',
                                    secondAmount: data.amount(
                                      'total_withdrawn',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 16,
                                  color: context.khidma.mutedInk,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (pending > 0) ...[
                      const SizedBox(height: 12),
                      _PendingRow(
                        count: pending,
                        onTap: () =>
                            DefaultTabController.of(context).animateTo(1),
                      ),
                    ],
                    const SizedBox(height: 24),
                    const _SectionTitle('Transactions'),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final option in <String?, String>{
                            null: 'All',
                            ..._sources,
                          }.entries)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(option.value),
                                selected: _source == option.key,
                                showCheckmark: false,
                                selectedColor: context.khidma.actionSurface,
                                backgroundColor: context.khidma.card,
                                side: BorderSide.none,
                                shape: const StadiumBorder(),
                                labelStyle: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                  color: _source == option.key
                                      ? Colors.white
                                      : context.khidma.mutedInk,
                                ),
                                onSelected: (_) {
                                  _source = option.key;
                                  _refresh();
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (entries.isEmpty)
                      const _EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'Your earnings start here',
                        message:
                            'Completed paid jobs and sales will appear here.',
                      )
                    else
                      _Surface(
                        child: Column(
                          children: [
                            for (final (index, entry) in entries.indexed) ...[
                              if (index > 0)
                                const Divider(
                                  height: 1,
                                  indent: 70,
                                  endIndent: 18,
                                  color: Color(0xFFF1EAE5),
                                ),
                              _TransactionRow(
                                entry: entry,
                                onTap: () => _detail(entry),
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (_more ?? data.hasMore)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: TextButton(
                          onPressed: _loadingMore
                              ? null
                              : () => _loadMore(data),
                          child: Text(_loadingMore ? 'Loading…' : 'Load more'),
                        ),
                      ),
                  ],
                ),
                ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                  children: [
                    _Surface(
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'TOTAL PAID OUT',
                              style: TextStyle(
                                fontSize: 11,
                                letterSpacing: 1.3,
                                fontWeight: FontWeight.w700,
                                color: context.khidma.mutedInk,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _money(data.amount('total_withdrawn')),
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1,
                              ),
                            ),
                            const SizedBox(height: 18),
                            OutlinedButton.icon(
                              onPressed: data.available > 0 && !_busy
                                  ? () => _withdraw(data)
                                  : null,
                              icon: const Icon(
                                Icons.north_east_rounded,
                                size: 18,
                              ),
                              label: const Text('Request withdrawal'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    const _SectionTitle('Withdrawal history'),
                    const SizedBox(height: 6),
                    Text(
                      'Track your requests and bank transfers.',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.khidma.mutedInk,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (data.withdrawals.isEmpty)
                      const _EmptyState(
                        icon: Icons.account_balance_outlined,
                        title: 'No withdrawals yet',
                        message: 'Your withdrawal requests will appear here.',
                      )
                    else
                      _Surface(
                        child: Column(
                          children: [
                            for (final (index, request)
                                in data.withdrawals.indexed) ...[
                              if (index > 0)
                                const Divider(
                                  height: 1,
                                  indent: 18,
                                  endIndent: 18,
                                  color: Color(0xFFF1EAE5),
                                ),
                              _WithdrawalRow(
                                request: request,
                                attentionService: widget.attentionService,
                                onTap: () => _withdrawalDetails(request),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _Surface extends StatelessWidget {
  const _Surface({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
    color: context.khidma.card,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({required this.available, required this.onWithdraw});
  final double available;
  final VoidCallback? onWithdraw;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: context.khidma.actionSurface,
      borderRadius: BorderRadius.circular(26),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Expanded(
              child: Text(
                'Available to withdraw',
                style: TextStyle(color: Color(0xFFD5C3B8), fontSize: 13),
              ),
            ),
            Icon(
              Icons.account_balance_wallet_outlined,
              color: Color(0xFFD5C3B8),
              size: 20,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          _money(available),
          style: const TextStyle(
            fontSize: 38,
            fontWeight: FontWeight.w700,
            letterSpacing: -1.5,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 22),
        FilledButton(
          onPressed: onWithdraw,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFEAD8CB),
            foregroundColor: KhidmaColors.primary,
            disabledBackgroundColor: Colors.white.withValues(alpha: .12),
            disabledForegroundColor: const Color(0xFFD5C3B8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            minimumSize: const Size.fromHeight(48),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(
                child: Text('Request withdrawal', textAlign: TextAlign.center),
              ),
              SizedBox(width: 8),
              Icon(Icons.north_east_rounded, size: 17),
            ],
          ),
        ),
      ],
    ),
  );
}

class _PairedAmounts extends StatelessWidget {
  const _PairedAmounts({
    required this.firstLabel,
    required this.firstAmount,
    required this.secondLabel,
    required this.secondAmount,
  });
  final String firstLabel, secondLabel;
  final double firstAmount, secondAmount;
  Widget _amount(String label, double amount) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12, color: KhidmaColors.mutedInk),
      ),
      const SizedBox(height: 7),
      Text(
        _money(amount),
        style: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -.4,
        ),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      if (MediaQuery.textScalerOf(context).scale(19) > 26 || c.maxWidth < 240) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _amount(firstLabel, firstAmount),
            const Divider(height: 28),
            _amount(secondLabel, secondAmount),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _amount(firstLabel, firstAmount)),
          Container(
            height: 46,
            width: 1,
            margin: const EdgeInsets.symmetric(horizontal: 18),
            color: const Color(0xFFF0E6DE),
          ),
          Expanded(child: _amount(secondLabel, secondAmount)),
        ],
      );
    },
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      letterSpacing: -.35,
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(color: context.khidma.mutedInk, fontSize: 12, height: 1.6),
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: (color ?? context.khidma.mutedInk).withValues(alpha: .08),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: color ?? context.khidma.mutedInk,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _WithdrawalStatus extends StatelessWidget {
  const _WithdrawalStatus(this.request);
  final WithdrawalRequest request;
  @override
  Widget build(BuildContext context) => _Pill(
    request.statusLabel,
    color: switch (request.status) {
      'processed' => const Color(0xFF33795B),
      'rejected' => const Color(0xFFB64036),
      'cancelled' => context.khidma.mutedInk,
      _ => context.khidma.accent,
    },
  );
}

class _PendingRow extends StatelessWidget {
  const _PendingRow({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: context.khidma.softGreen,
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(
              Icons.schedule_rounded,
              color: context.khidma.accent,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$count withdrawal${count == 1 ? '' : 's'} in progress',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: context.khidma.accent,
            ),
          ],
        ),
      ),
    ),
  );
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.entry, required this.onTap});
  final EarningEntry entry;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, c) {
          final compact =
              c.maxWidth < 290 ||
              MediaQuery.textScalerOf(context).scale(14) > 20;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: context.khidma.softGreen.withValues(alpha: .7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _sourceIcon(entry.sourceType),
                  size: 19,
                  color: context.khidma.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.customer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.khidma.mutedInk,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      fmtDateTime(entry.date),
                      style: TextStyle(
                        color: context.khidma.mutedInk,
                        fontSize: 10,
                      ),
                    ),
                    if (compact) ...[
                      const SizedBox(height: 10),
                      Text(
                        '+${_money(entry.amount)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '+${_money(entry.amount)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _Pill(
                      entry.paymentMethod == 'toyyibpay'
                          ? 'ToyyibPay'
                          : entry.paymentMethod == 'cash'
                          ? 'Cash'
                          : 'Method unknown',
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class _WithdrawalRow extends StatelessWidget {
  const _WithdrawalRow({
    required this.request,
    required this.onTap,
    this.attentionService,
  });
  final NavigationAttentionService? attentionService;
  final WithdrawalRequest request;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AttentionViewed(
    kind: 'withdrawal',
    service: attentionService,
    id: request.id,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 18,
                runSpacing: 10,
                children: [
                  Text(
                    _money(request.amount),
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.5,
                    ),
                  ),
                  _WithdrawalStatus(request),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${request.bankName} · ${request.maskedAccount}',
              style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    fmtDateTime(request.createdAt),
                    style: TextStyle(
                      fontSize: 11,
                      color: context.khidma.mutedInk,
                    ),
                  ),
                ),
                Text(
                  'View details',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: context.khidma.accent,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 15,
                  color: context.khidma.accent,
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });
  final IconData icon;
  final String title, message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
    child: Column(
      children: [
        Icon(icon, size: 30, color: context.khidma.mutedInk),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: context.khidma.mutedInk,
            height: 1.5,
          ),
        ),
      ],
    ),
  );
}

class _SheetContent extends StatelessWidget {
  const _SheetContent({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 24),
          ...children,
        ],
      ),
    ),
  );
}

class _SheetAmount extends StatelessWidget {
  const _SheetAmount({required this.label, required this.amount});
  final String label;
  final double amount;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(color: context.khidma.mutedInk, fontSize: 13),
      ),
      const SizedBox(height: 7),
      Text(
        _money(amount),
        style: const TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w700,
          letterSpacing: -1,
        ),
      ),
    ],
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value, {this.icon});
  final String label, value;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: LayoutBuilder(
      builder: (context, c) {
        final labelWidget = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: context.khidma.mutedInk),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                style: TextStyle(color: context.khidma.mutedInk, fontSize: 12),
              ),
            ),
          ],
        );
        if (c.maxWidth < 260 ||
            MediaQuery.textScalerOf(context).scale(12) > 17) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              labelWidget,
              const SizedBox(height: 6),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: labelWidget),
            const SizedBox(width: 12),
            Expanded(
              flex: 6,
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _ReferenceLabel extends StatelessWidget {
  const _ReferenceLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, color: context.khidma.mutedInk),
    ),
  );
}

class _WithdrawalForm extends StatefulWidget {
  const _WithdrawalForm({required this.available, required this.service});
  final double available;
  final EarningsService service;
  @override
  State<_WithdrawalForm> createState() => _WithdrawalFormState();
}

class _WithdrawalFormState extends State<_WithdrawalForm> {
  final _key = GlobalKey<FormState>();
  final _requestKey = campusRequestId();
  final _amount = TextEditingController(),
      _bank = TextEditingController(),
      _account = TextEditingController(),
      _name = TextEditingController();
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _amount.dispose();
    _bank.dispose();
    _account.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_key.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.requestWithdrawal(
        amount: double.parse(_amount.text),
        requestKey: _requestKey,
        bankName: _bank.text.trim(),
        accountNumber: _account.text.trim(),
        accountHolderName: _name.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } on EarningsException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    counterText: '',
    prefixIcon: Icon(icon, size: 19, color: context.khidma.mutedInk),
    filled: true,
    fillColor: context.khidma.background,
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: _key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Request withdrawal',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Available: ${_money(widget.available)}',
                style: TextStyle(fontSize: 13, color: context.khidma.mutedInk),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _amount,
                enabled: !_busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                ),
                decoration: InputDecoration(
                  labelText: 'Amount',
                  prefixText: 'RM ',
                  filled: true,
                  fillColor: context.khidma.background,
                ),
                validator: (v) {
                  final n = double.tryParse(v ?? '');
                  return n == null ||
                          !n.isFinite ||
                          n <= 0 ||
                          n > widget.available ||
                          !RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(v!)
                      ? 'Enter an amount within your balance (up to 2 decimals).'
                      : null;
                },
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () =>
                            _amount.text = widget.available.toStringAsFixed(2),
                  child: const Text('Use available balance'),
                ),
              ),
              const SizedBox(height: 12),
              const _SectionTitle('Bank details'),
              const SizedBox(height: 16),
              TextFormField(
                controller: _bank,
                enabled: !_busy,
                maxLength: 100,
                textCapitalization: TextCapitalization.words,
                decoration: _decoration(
                  'Bank name',
                  Icons.account_balance_outlined,
                ),
                validator: (v) =>
                    v?.trim().isEmpty != false ? 'Enter your bank name.' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _account,
                enabled: !_busy,
                maxLength: 34,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _decoration(
                  'Account number',
                  Icons.credit_card_outlined,
                ),
                validator: (v) => !RegExp(r'^\d{4,34}$').hasMatch(v ?? '')
                    ? 'Enter a valid account number.'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _name,
                enabled: !_busy,
                maxLength: 150,
                textCapitalization: TextCapitalization.words,
                decoration: _decoration(
                  'Account holder name',
                  Icons.person_outline_rounded,
                ),
                validator: (v) => v?.trim().isEmpty != false
                    ? 'Enter the account holder name.'
                    : null,
              ),
              const SizedBox(height: 20),
              const _Note(
                'Your requested amount is reserved while admin reviews it.',
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.red, height: 1.4),
                  ),
                ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'Submitting…' : 'Submit request'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
