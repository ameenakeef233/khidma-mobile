import 'dart:async';

import 'package:flutter/material.dart';

import '../pages/booking_detail_page.dart';
import '../pages/carpool_ride_detail_page.dart';
import '../pages/community_page.dart';
import '../pages/delivery_detail_page.dart';
import '../services/app_mode_service.dart';
import '../services/campus_service.dart';
import '../services/job_handoff_service.dart';
import 'app_mode_host.dart';
import 'khidma_design.dart';

Future<void> openJobHandoffChat(
  BuildContext context,
  String id, {
  JobHandoffService? service,
}) async {
  final handoffs = service ?? JobHandoffService();
  try {
    final offer = await handoffs.get(id);
    if (!context.mounted) return;
    final incoming = offer.toDriverId == handoffs.userId;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CampusConversationPage(
          peerId: incoming ? offer.fromDriverId : offer.toDriverId,
          title: incoming ? offer.fromName : offer.toName,
          service: CampusService(client: handoffs.client),
        ),
      ),
    );
  } catch (_) {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to open this handover chat. Try again.'),
        ),
      );
  }
}

class JobHandoffChatCard extends StatefulWidget {
  const JobHandoffChatCard({
    super.key,
    required this.offer,
    this.service,
    this.onChanged,
  });
  final JobHandoff offer;
  final JobHandoffService? service;
  final VoidCallback? onChanged;
  @override
  State<JobHandoffChatCard> createState() => _JobHandoffChatCardState();
}

class _JobHandoffChatCardState extends State<JobHandoffChatCard> {
  late final service = widget.service ?? JobHandoffService();
  String? response, error;
  bool busy = false;
  late final Timer tick;
  @override
  void initState() {
    super.initState();
    tick = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant JobHandoffChatCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offer.id != widget.offer.id ||
        oldWidget.offer.status != widget.offer.status)
      response = null;
  }

  @override
  void dispose() {
    tick.cancel();
    super.dispose();
  }

  Future<void> respond(String action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (action == 'accept' && !service.inDriverMode) {
        final mode = AccountModeScope.maybeOf(context)?.service;
        if (mode?.canDrive != true)
          throw const JobHandoffException(
            'Switch to Job mode to accept this handover.',
          );
        await mode!.switchTo(AppMode.driver);
      }
      final result = await service.respond(widget.offer.id, action);
      if (!mounted) return;
      setState(() => response = result);
      widget.onChanged?.call();
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is JobHandoffException
              ? e.message
              : 'Unable to update this handover. Try again.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void openJob() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => switch (widget.offer.kind) {
        'transport' => BookingDetailPage(
          bookingId: widget.offer.jobId,
          isDriver: true,
        ),
        'delivery' => DeliveryDetailPage(requestId: widget.offer.jobId),
        _ => CarpoolRideDetailPage(rideId: widget.offer.jobId),
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final incoming = offer.toDriverId == service.userId;
    final outgoing = offer.fromDriverId == service.userId;
    final status = response ?? offer.statusAt(DateTime.now());
    final canAccept =
        service.inDriverMode ||
        AccountModeScope.maybeOf(context)?.service.canDrive == true;
    final label = switch (status) {
      'pending' => 'Awaiting response',
      'accepted' => 'Accepted',
      'declined' => 'Rejected',
      'cancelled' => 'Cancelled',
      'expired' => 'Expired',
      _ => 'No longer available',
    };
    return Material(
      color: context.khidma.card,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  Icons.swap_horiz_rounded,
                  size: 20,
                  color: context.khidma.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${switch (offer.kind) {
                      'transport' => 'Private ride',
                      'delivery' => 'Delivery',
                      _ => 'Carpool',
                    }} handover',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '${offer.pickup} → ${offer.destination}',
              style: const TextStyle(height: 1.4),
            ),
            const SizedBox(height: 6),
            Text(
              'RM ${offer.fare.toStringAsFixed(2)}${offer.kind == 'carpool' ? ' / seat' : ''}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: context.khidma.accent,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: status == 'pending'
                    ? Colors.red.shade700
                    : context.khidma.mutedInk,
              ),
            ),
            if (status == 'pending') ...[
              const SizedBox(height: 6),
              Text(
                incoming
                    ? 'Accept to take responsibility for this job.'
                    : 'You keep this job until the other driver accepts.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: context.khidma.mutedInk,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Respond before ${TimeOfDay.fromDateTime(offer.expiresAt.toLocal()).format(context)}',
                style: TextStyle(fontSize: 11, color: context.khidma.mutedInk),
              ),
              const SizedBox(height: 12),
              if (incoming) ...[
                if (!canAccept)
                  const Text(
                    'Switch to Job mode to accept.',
                    style: TextStyle(fontSize: 12),
                  ),
                FilledButton(
                  onPressed: busy || !canAccept
                      ? null
                      : () => respond('accept'),
                  child: Text(busy ? 'Updating…' : 'Accept'),
                ),
                OutlinedButton(
                  onPressed: busy ? null : () => respond('decline'),
                  child: const Text('Reject'),
                ),
              ] else if (outgoing)
                OutlinedButton(
                  onPressed: busy ? null : () => respond('cancel'),
                  child: const Text('Cancel request'),
                ),
            ],
            if (status == 'accepted' && incoming && service.inDriverMode)
              TextButton.icon(
                onPressed: openJob,
                icon: const Icon(Icons.work_outline),
                label: const Text('Open assigned job'),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
          ],
        ),
      ),
    );
  }
}
