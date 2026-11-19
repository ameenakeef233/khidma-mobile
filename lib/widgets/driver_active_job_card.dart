import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/transport_booking.dart';
import '../pages/booking_detail_page.dart';
import '../services/auth_service.dart';
import '../services/booking_service.dart';
import '../services/driver_status_service.dart';
import 'driver_location_broadcaster.dart';
import 'khidma_design.dart';
import 'app_overlay.dart';
import 'navigate_button.dart';
import 'trip_ui.dart';

class DriverActiveJobSection extends StatefulWidget {
  const DriverActiveJobSection({super.key});

  @override
  State<DriverActiveJobSection> createState() => _DriverActiveJobSectionState();
}

class _DriverActiveJobSectionState extends State<DriverActiveJobSection> {
  final _service = BookingService();
  bool _isDriver = false;
  bool _online = false;
  Timer? _timer;
  late final Stream<List<TransportBooking>> _jobs = _service.watchMyAcceptedJobs();
  late final Stream<List<TransportBooking>> _available =
      _service.watchAvailableBookings();

  @override
  void initState() {
    super.initState();
    AuthService().getCurrentUserRole().then((role) {
      if (!mounted) return;
      setState(() => _isDriver = role == 2);
      if (role == 2) {
        _refreshOnline();
        _timer = Timer.periodic(
          const Duration(seconds: 5),
          (_) => _refreshOnline(),
        );
      }
    });
  }

  Future<void> _refreshOnline() async {
    try {
      final on = await DriverStatusService().getMyActiveStatus();
      if (mounted && on != _online) setState(() => _online = on);
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isDriver) return const SizedBox.shrink();
    final myId = Supabase.instance.client.auth.currentUser?.id;

    return StreamBuilder<List<TransportBooking>>(
      stream: _jobs,
      builder: (context, jobSnap) {
        final jobs = (jobSnap.data ?? [])
            .where((b) => b.status == 'accepted' || b.status == 'in_progress')
            .toList();

        return StreamBuilder<List<TransportBooking>>(
          stream: _available,
          builder: (context, availSnap) {
            // semua booking yang driver ni dah ambil (apa-apa status)
            final myJobIds =
                (jobSnap.data ?? []).map((b) => b.id).toSet();

            final fresh = _online
                ? (availSnap.data ?? [])
                    .where(
                      (b) =>
                          b.riderId != myId &&
                          b.status == 'finding_driver' &&
                          !myJobIds.contains(b.id),
                    )
                    .take(3)
                    .toList()
                : <TransportBooking>[];

            if (jobs.isEmpty && fresh.isEmpty) return const SizedBox.shrink();

            return Padding(
              padding: const EdgeInsets.only(bottom: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (jobs.isNotEmpty) ...[
                    _Title('Job aktif'),
                    DriverLocationBroadcaster(
                      child: Column(
                        children: jobs
                            .map((b) => _DriverJobCard(booking: b))
                            .toList(),
                      ),
                    ),
                  ],
                  if (fresh.isNotEmpty) ...[
                    _Title('Booking baru (${fresh.length})'),
                    ...fresh.map((b) => _NewBookingCard(booking: b)),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w800,
        color: KhidmaColors.ink,
      ),
    ),
  );
}

// ---------- Job aktif ----------
class _DriverJobCard extends StatefulWidget {
  const _DriverJobCard({required this.booking});
  final TransportBooking booking;

  @override
  State<_DriverJobCard> createState() => _DriverJobCardState();
}

class _DriverJobCardState extends State<_DriverJobCard> {
  final _service = BookingService();
  bool _busy = false;

  Future<void> _advance() async {
    final b = widget.booking;
    final starting = b.status == 'accepted';

    if (!starting) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Complete trip?'),
          content: const Text('Make sure the passenger has arrived at the destination.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Not yet'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Yes, complete'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    setState(() => _busy = true);
    try {
      if (starting) {
        await _service.startTrip(b.id);
        if (mounted) await AppOverlay.success('Trip started', 'The trip is now in progress.');
      } else {
        await _service.completeTrip(b.id);
        if (mounted) await AppOverlay.success('Trip completed', 'The booking has been completed.');
      }
    } on BookingException catch (e) {
      if (mounted) AppOverlay.error('Could not update trip', e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final starting = b.status == 'accepted';

    return TripCardShell(
      title: starting ? 'Head to pickup' : 'On the way',
      color: starting ? Colors.green : kBlue,
      fare: b.fare,
      status: b.status,
      pickup: b.pickupName,
      destination: b.destinationName,
      personId: b.riderId,
      personSubtitle: 'Passenger',
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BookingDetailPage(bookingId: b.id, isDriver: true),
        ),
      ),
      actions: Column(
        children: [
          NavigateButton(booking: b),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _busy ? null : _advance,
            icon: _busy
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    starting ? Icons.play_arrow_rounded : Icons.flag_rounded,
                  ),
            label: Text(starting ? 'START TRIP' : 'COMPLETE TRIP'),
            style: FilledButton.styleFrom(
              backgroundColor: starting ? kBlue : kGreen,
              minimumSize: const Size.fromHeight(52),
              textStyle: const TextStyle(
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- Booking baru ----------
class _NewBookingCard extends StatefulWidget {
  const _NewBookingCard({required this.booking});
  final TransportBooking booking;

  @override
  State<_NewBookingCard> createState() => _NewBookingCardState();
}

class _NewBookingCardState extends State<_NewBookingCard> {
  bool _busy = false;

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      await BookingService().acceptBooking(widget.booking.id);
      if (mounted) await AppOverlay.success('Booking accepted', 'You have accepted this transport booking.');
    } on BookingException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Failed to accept booking.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    AppOverlay.error('Could not accept booking', m);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KhidmaColors.card,
        borderRadius: KhidmaLayout.cardRadius,
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const StatusChip('request baru', color: Colors.orange),
              const Spacer(),
              Text(
                'RM ${b.fare.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                  color: KhidmaColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          PersonChip(userId: b.riderId, subtitle: 'Passenger'),
          const SizedBox(height: 14),
          RouteBlock(pickup: b.pickupName, destination: b.destinationName),
          const SizedBox(height: 10),
          Text(
            '${b.distanceKm.toStringAsFixed(1)} km · ${fmtDateTime(b.scheduledAt)}',
            style: TextStyle(color: KhidmaColors.mutedInk, fontSize: 12),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _accept,
            icon: _busy
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(_busy ? 'Accepting...' : 'ACCEPT'),
            style: FilledButton.styleFrom(
              backgroundColor: KhidmaColors.primary,
              minimumSize: const Size.fromHeight(50),
              textStyle: const TextStyle(
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}