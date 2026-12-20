import 'page_refresh.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../services/booking_service.dart';
import '../services/carpool_service.dart';
import '../services/delivery_service.dart';
import 'home_active_dashboard.dart';
import 'khidma_design.dart';

/// Normal mode only hints at work. Acceptance and job controls live in Job mode.
class DriverJobHint extends StatefulWidget {
  const DriverJobHint({super.key, required this.onOpenJobs, this.counts});
  final VoidCallback onOpenJobs;
  final List<Stream<int>>? counts;

  @override
  State<DriverJobHint> createState() => _DriverJobHintState();
}

class _DriverJobHintState extends State<DriverJobHint>
    with PageRefreshParticipant<DriverJobHint> {
  final List<StreamSubscription<int>> _subscriptions = [];
  final Map<int, int> _counts = {};
  final Set<int> _errors = {};
  final _firstResponses = <Completer<void>>[];

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  Future<void> _subscribe() async {
    final sources = widget.counts ?? _liveCounts();
    final ready = <Completer<void>>[];
    for (final (index, source) in sources.indexed) {
      final first = Completer<void>();
      ready.add(first);
      _firstResponses.add(first);
      _subscriptions.add(
        source.listen(
          (value) {
            if (!first.isCompleted) first.complete();
            if (mounted) {
              setState(() {
                _counts[index] = value;
                _errors.remove(index);
              });
            }
          },
          onError: (Object _) {
            if (!first.isCompleted) first.complete();
            if (mounted) setState(() => _errors.add(index));
          },
          onDone: () {
            if (!first.isCompleted) first.complete();
          },
        ),
      );
    }
    await Future.wait(ready.map((r) => r.future))
        .then<void>((_) {})
        .timeout(
          const Duration(seconds: 20),
          onTimeout: () {
            if (mounted) setState(() => _errors.add(-1));
          },
        );
    _firstResponses.removeWhere(ready.contains);
  }

  @override
  Future<void> refreshData() async {
    for (final response in _firstResponses) {
      if (!response.isCompleted) response.complete();
    }
    await Future.wait(_subscriptions.map((s) => s.cancel()));
    _subscriptions.clear();
    if (!mounted) return;
    _errors.clear();
    await _subscribe();
  }

  List<Stream<int>> _liveCounts() {
    final solo = BookingService();
    final delivery = DeliveryService();
    final carpool = CarpoolService();
    final userId = solo.currentUserId ?? '';
    return [
      solo.watchAvailableBookings().map((rows) => rows.length),
      delivery.watchAvailableRequests().map((rows) => rows.length),
      solo.watchMyAcceptedJobs().map(
        (rows) => activeDriverSolo(rows, userId).length,
      ),
      delivery.watchMyAcceptedRequests().map(
        (rows) => activeDriverDeliveries(rows, userId).length,
      ),
      carpool.watchMyRidesAsDriver().map(
        (rows) => activeDriverCarpool(rows, userId, DateTime.now()).length,
      ),
    ];
  }

  @override
  void dispose() {
    for (final response in _firstResponses) {
      if (!response.isCompleted) response.complete();
    }
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final available = (_counts[0] ?? 0) + (_counts[1] ?? 0);
    final active = (_counts[2] ?? 0) + (_counts[3] ?? 0) + (_counts[4] ?? 0);
    String quantity(int index, String singular, String plural) {
      final count = _counts[index] ?? 0;
      return '$count ${count == 1 ? singular : plural}';
    }

    final requests = [
      if ((_counts[0] ?? 0) > 0)
        quantity(0, 'solo ride request', 'solo ride requests'),
      if ((_counts[1] ?? 0) > 0)
        quantity(1, 'delivery request', 'delivery requests'),
    ].join(' · ');
    final ongoing = [
      if ((_counts[2] ?? 0) > 0) quantity(2, 'solo ride', 'solo rides'),
      if ((_counts[3] ?? 0) > 0) quantity(3, 'delivery', 'deliveries'),
      if ((_counts[4] ?? 0) > 0) quantity(4, 'carpool ride', 'carpool rides'),
    ].join(' · ');
    final title = _errors.isNotEmpty
        ? 'Job updates unavailable'
        : _counts.isEmpty
        ? 'Checking job requests…'
        : available > 0
        ? 'New job requests'
        : 'No new job requests';

    return Material(
      color: context.khidma.softGreen,
      borderRadius: KhidmaLayout.smallRadius,
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: const Icon(Icons.work_outline, size: 24),
        title: Text(
          title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        subtitle: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (requests.isNotEmpty) Text(requests),
            if (active > 0) Text('Your ongoing jobs: $ongoing'),
            const SizedBox(height: 4),
            Text(
              'Tap to switch to Job mode and view jobs.',
              style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
            ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right, size: 18),
        onTap: widget.onOpenJobs,
      ),
    );
  }
}
