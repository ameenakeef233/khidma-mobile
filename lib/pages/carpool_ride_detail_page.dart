import 'payment_review_page.dart';
import '../widgets/transaction_review.dart';
import '../widgets/job_handoff_widgets.dart';
import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';
import 'campus_private_share_page.dart';
import '../models/shared_resource.dart';
import '../services/campus_service.dart';
import '../widgets/campus_sharing.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/carpool_booking.dart';
import '../models/carpool_ride.dart';
import '../services/carpool_service.dart';
import '../services/payment_service.dart';
import '../services/profile_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/app_overlay.dart';
import 'carpool_chat_page.dart';
import '../widgets/live_driver_distance_card.dart';
import '../widgets/sos_button.dart';
import 'edit_carpool_ride_page.dart';
import '../widgets/trip_ui.dart';
import '../widgets/driver_location_broadcaster.dart';
import '../widgets/carpool_journey_confirmation.dart';
import '../widgets/carpool_leave_confirmation.dart';

class CarpoolRideDetailPage extends StatefulWidget {
  const CarpoolRideDetailPage({
    super.key,
    required this.rideId,
    this.carpoolService,
  });

  final String rideId;
  final CarpoolService? carpoolService;

  @override
  State<CarpoolRideDetailPage> createState() => _CarpoolRideDetailPageState();
}

class _CarpoolRideDetailPageState extends State<CarpoolRideDetailPage> {
  late final _carpoolService = widget.carpoolService ?? CarpoolService();
  final _profileService = ProfileService();
  final _paymentService = PaymentService();
  bool _isBusy = false;
  Timer? _joinCutoffTimer;
  DateTime? _scheduledJoinCutoff;
  late Stream<CarpoolRide?> _rideStream = _carpoolService.watchRide(
    widget.rideId,
  );

  String? get _myId => Supabase.instance.client.auth.currentUser?.id;

  void _scheduleJoinCutoff(CarpoolRide ride) {
    if (!ride.isPreStart) {
      _joinCutoffTimer?.cancel();
      _scheduledJoinCutoff = null;
      return;
    }
    final now = DateTime.now();
    final cutoffs = [
      ride.departureAt.subtract(const Duration(hours: 1)),
      if (ride.status == 'open' && ride.seatsRemaining > 0)
        ride.departureAt.subtract(const Duration(minutes: 5)),
    ].where((time) => time.isAfter(now)).toList()..sort();
    if (cutoffs.isEmpty) {
      _joinCutoffTimer?.cancel();
      _scheduledJoinCutoff = null;
      return;
    }
    final cutoff = cutoffs.first;
    if (_scheduledJoinCutoff == cutoff) return;
    _joinCutoffTimer?.cancel();
    _scheduledJoinCutoff = cutoff;
    final delay = cutoff.difference(DateTime.now());
    if (delay.isNegative || delay == Duration.zero) return;
    _joinCutoffTimer = Timer(delay, () {
      _scheduledJoinCutoff = null;
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _joinCutoffTimer?.cancel();
    super.dispose();
  }

  Future<void> _changeJourney(CarpoolRide ride) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    final starting = ride.canStart;
    try {
      final confirmed = await confirmCarpoolJourneyChange(
        context,
        starting: starting,
      );
      if (!confirmed || !mounted) return;
      await AppOverlay.run(
        starting ? 'Starting trip...' : 'Completing trip...',
        () => starting
            ? _carpoolService.startRide(ride.id)
            : _carpoolService.completeRide(ride.id),
      );
      if (mounted)
        await AppOverlay.success(starting ? 'Trip started' : 'Trip completed');
    } on CarpoolException catch (error) {
      if (mounted)
        await AppOverlay.error('Unable to update trip', error.message);
    } catch (_) {
      if (mounted)
        await AppOverlay.error(
          'Unable to update trip',
          'Please check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _requestSeats(CarpoolRide ride) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await AppOverlay.run(
        'Joining carpool...',
        () => _carpoolService.requestBooking(rideId: ride.id, seats: 1),
      );
      if (mounted) {
        await AppOverlay.success(
          'Seat confirmed',
          'You have joined this ride.',
        );
      }
    } on CarpoolException catch (error) {
      if (mounted) await AppOverlay.error('Unable to join ride', error.message);
    } catch (error) {
      if (mounted)
        await AppOverlay.error(
          'Something went wrong',
          'Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _leaveRide(CarpoolBooking booking, CarpoolRide ride) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final late = ride.isLateCancellation(DateTime.now());
      final confirm = await confirmCarpoolLeave(context, late: late);
      if (!confirm || !mounted) return;
      await AppOverlay.run(
        'Leaving carpool...',
        () => _carpoolService.cancelBooking(booking.id),
      );
      if (mounted) {
        await AppOverlay.success(
          'You left the ride',
          ride.canJoin(DateTime.now())
              ? 'Your seat is now available for another student.'
              : 'Your booking has been cancelled.',
        );
      }
    } on CarpoolException catch (error) {
      if (mounted)
        await AppOverlay.error('Unable to leave ride', error.message);
    } catch (error) {
      if (mounted)
        await AppOverlay.error(
          'Something went wrong',
          'Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _markPaid(String bookingId) async {
    try {
      await AppOverlay.run(
        'Updating payment status...',
        () => _carpoolService.markBookingAsPaid(bookingId),
      );
      if (mounted)
        await AppOverlay.success('Payment updated', 'Booking marked as paid.');
    } on CarpoolException catch (error) {
      if (mounted)
        await AppOverlay.error('Unable to update payment', error.message);
    } catch (error) {
      if (mounted)
        await AppOverlay.error(
          'Something went wrong',
          'Check your connection and try again.',
        );
    }
  }

  Future<void> _payNow(CarpoolBooking booking, CarpoolRide ride) async {
    if (_isBusy || ride.status == 'cancelled') return;
    setState(() => _isBusy = true);
    try {
      final opened = await reviewPayment(
        context,
        loadQuote: () => _paymentService.getCarpoolQuote(booking.id),
        onConfirm: (quote) async => openPaymentUrl(
          await _paymentService.createCarpoolPaymentUrl(
            booking.id,
            reviewedTotal: quote.total,
          ),
        ),
      );
      if (!opened) return;
      if (mounted)
        await AppOverlay.info(
          'Payment page opened',
          'Your seat is already confirmed. Complete your payment on the payment page.',
        );
    } on PaymentException catch (error) {
      if (mounted)
        await AppOverlay.error('Unable to open payment', error.message);
    } catch (error) {
      if (mounted)
        await AppOverlay.error(
          'Something went wrong',
          'Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(
        title: const Text('Ride details'),
        actions: [
          if (CampusService.enabled)
            IconButton(
              tooltip: 'Share in Khidma',
              icon: const Icon(Icons.send_outlined),
              onPressed: () => showCampusShare(
                context,
                SharedResource('carpool', widget.rideId),
              ),
            ),
          if (CampusService.enabled)
            CampusPublishButton(
              resource: SharedResource('carpool', widget.rideId),
            ),
        ],
      ),
      body: StreamBuilder<CarpoolRide?>(
        stream: _rideStream,
        builder: (context, rideSnapshot) {
          final ride = rideSnapshot.data;
          if (rideSnapshot.hasError ||
              rideSnapshot.connectionState == ConnectionState.done) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Unable to load ride.'),
                  TextButton(
                    onPressed: () => setState(() {
                      _rideStream = _carpoolService.watchRide(widget.rideId);
                    }),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }
          if (ride == null) {
            return rideSnapshot.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator())
                : const Center(child: Text('Ride not found.'));
          }
          _scheduleJoinCutoff(ride);
          final isDriverOfRide = ride.driverId == _myId;
          if (isDriverOfRide !=
              (AppModeService.currentMode == AppMode.driver)) {
            return ModeRestrictedPage(
              requiredMode: isDriverOfRide ? AppMode.driver : AppMode.normal,
            );
          }
          final joined = ride.totalSeats - ride.seatsRemaining;

          final content = ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              if (ride.driverChangedAt != null && !isDriverOfRide)
                const DriverChangedNotice(),
              if (isDriverOfRide && ride.isPreStart) ...[
                JobHandoffButton(kind: 'carpool', jobId: ride.id),
                const SizedBox(height: 12),
              ],
              // Kad utama: driver + route
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: context.khidma.card,
                  borderRadius: KhidmaLayout.cardRadius,
                  boxShadow: KhidmaLayout.cardShadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: PersonChip(
                            userId: ride.driverId,
                            subtitle: isDriverOfRide
                                ? 'You (driver)'
                                : 'Driver',
                            radius: 26,
                          ),
                        ),
                        StatusChip(ride.status),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Divider(height: 1),
                    ),
                    RouteBlock(
                      pickup: ride.pickupName,
                      destination: ride.destinationName,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3 info tile
              Row(
                children: [
                  Expanded(
                    child: _InfoTile(
                      icon: Icons.schedule,
                      label: 'Departure',
                      value: fmtDateTime(ride.departureAt),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _InfoTile(
                      icon: Icons.payments_outlined,
                      label: 'Price',
                      value: 'RM ${ride.pricePerSeat.toStringAsFixed(2)}/seat',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Seats
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.khidma.card,
                  borderRadius: KhidmaLayout.smallRadius,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.event_seat_outlined,
                          size: 18,
                          color: context.khidma.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$joined/${ride.totalSeats} seats filled',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: context.khidma.primary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          ride.seatsRemaining == 0
                              ? 'Full'
                              : '${ride.seatsRemaining} remaining',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: ride.seatsRemaining == 0
                                ? Colors.red
                                : context.khidma.mutedInk,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SeatMeter(joined: joined, total: ride.totalSeats),
                  ],
                ),
              ),

              if (ride.notes != null && ride.notes!.isNotEmpty) ...[
                const SizedBox(height: 10),
                _InfoTile(
                  icon: Icons.sticky_note_2_outlined,
                  label: 'Notes',
                  value: ride.notes!,
                ),
              ],
              const SizedBox(height: 20),

              if (isDriverOfRide) ...[
                if (ride.canStart || ride.canComplete) ...[
                  FilledButton.icon(
                    icon: Icon(
                      ride.canStart ? Icons.play_arrow : Icons.flag_outlined,
                    ),
                    label: Text(ride.canStart ? 'Start Trip' : 'Complete Trip'),
                    onPressed: _isBusy ? null : () => _changeJourney(ride),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (ride.status == 'open') ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.close, color: Colors.red),
                          label: const Text(
                            'Cancel ride',
                            style: TextStyle(color: Colors.red),
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: _isBusy
                              ? null
                              : () async {
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: const Text('Cancel Ride'),
                                      content: const Text(
                                        'Cancel this ride? Riders who have already requested will be notified.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, false),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(context, true),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: Colors.red,
                                          ),
                                          child: const Text('Cancel Ride'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirm == true) {
                                    try {
                                      await AppOverlay.run(
                                        'Cancelling ride...',
                                        () =>
                                            _carpoolService.cancelRide(ride.id),
                                      );
                                      if (context.mounted) {
                                        await AppOverlay.success(
                                          'Ride cancelled',
                                        );
                                        if (context.mounted)
                                          Navigator.pop(context);
                                      }
                                    } catch (error) {
                                      if (context.mounted) {
                                        await AppOverlay.error(
                                          'Unable to cancel ride',
                                          'Check your connection and try again.',
                                        );
                                      }
                                    }
                                  }
                                },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Edit ride'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: _isBusy
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        EditCarpoolRidePage(ride: ride),
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
                if (ride.status == 'full') ...[
                  OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit notes'),
                    onPressed: _isBusy
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EditCarpoolRidePage(ride: ride),
                            ),
                          ),
                  ),
                  const SizedBox(height: 16),
                ],
                _DriverRequestsSection(
                  rideId: ride.id,
                  completed: ride.status == 'completed',
                  carpoolService: _carpoolService,
                  profileService: _profileService,
                  onMarkPaid: _markPaid,
                ),
              ] else
                _RiderRequestSection(
                  ride: ride,
                  carpoolService: _carpoolService,
                  profileService: _profileService,
                  isBusy: _isBusy,
                  onRequestSeats: () => _requestSeats(ride),
                  onLeaveRide: (booking) => _leaveRide(booking, ride),
                  onPayNow: (booking) => _payNow(booking, ride),
                ),
            ],
          );
          return isDriverOfRide && !ride.isFinished
              ? DriverLocationBroadcaster(child: content)
              : content;
        },
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.khidma.card,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: context.khidma.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.khidma.mutedInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: context.khidma.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverRequestsSection extends StatelessWidget {
  const _DriverRequestsSection({
    required this.rideId,
    required this.completed,
    required this.carpoolService,
    required this.profileService,
    required this.onMarkPaid,
  });

  final String rideId;
  final bool completed;
  final CarpoolService carpoolService;
  final ProfileService profileService;
  final ValueChanged<String> onMarkPaid;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CarpoolBooking>>(
      stream: carpoolService.watchBookingsForRide(rideId),
      builder: (context, snapshot) {
        if (snapshot.hasError ||
            snapshot.connectionState == ConnectionState.done) {
          return const Text(
            'Unable to load passengers. Reopen ride details to retry.',
          );
        }
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final bookings = snapshot.data!
            .where(
              (booking) =>
                  booking.status == 'accepted' || booking.status == 'completed',
            )
            .toList();
        if (bookings.isEmpty) {
          return Text(
            'No passengers have joined yet.',
            style: TextStyle(color: context.khidma.mutedInk),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Passengers',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            ...bookings.map(
              (booking) => FutureBuilder<ProfileInfo?>(
                future: profileService.getProfile(booking.riderId),
                builder: (context, profileSnapshot) {
                  final riderName = profileSnapshot.data?.name ?? '...';
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: context.khidma.card,
                      borderRadius: KhidmaLayout.smallRadius,
                      boxShadow: KhidmaLayout.cardShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '$riderName · ${booking.seatsRequested} seat',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.chat_bubble_outline),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => CarpoolChatPage(
                                      bookingId: booking.id,
                                      otherPartyName: riderName,
                                      otherPartyId: booking.riderId,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                        Text(
                          'Status: ${booking.status} · ${booking.paymentStatus}',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.khidma.mutedInk,
                          ),
                        ),
                        if (CampusService.enabled && completed)
                          TransactionReviewCard(
                            kind: 'carpool',
                            sourceId: booking.id,
                          ),
                        const SizedBox(height: 8),
                        if (CampusService.enabled)
                          PublicReputation(
                            userId: booking.riderId,
                            role: 'passenger',
                          ),
                        if (booking.paymentStatus != 'paid')
                          SizedBox(
                            width: double.infinity,
                            child: TextButton(
                              onPressed: () => onMarkPaid(booking.id),
                              child: const Text('Mark as Paid (cash)'),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RiderRequestSection extends StatelessWidget {
  const _RiderRequestSection({
    required this.ride,
    required this.carpoolService,
    required this.profileService,
    required this.isBusy,
    required this.onRequestSeats,
    required this.onLeaveRide,
    required this.onPayNow,
  });

  final CarpoolRide ride;
  final CarpoolService carpoolService;
  final ProfileService profileService;
  final bool isBusy;
  final VoidCallback onRequestSeats;
  final ValueChanged<CarpoolBooking> onLeaveRide;
  final ValueChanged<CarpoolBooking> onPayNow;

  Widget _banner(IconData icon, Color color, String title, String sub) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.w800, color: color),
                ),
                Text(sub, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<CarpoolBooking?>(
      stream: carpoolService.watchMyBookingForRide(ride.id),
      builder: (context, snapshot) {
        if (snapshot.hasError ||
            snapshot.connectionState == ConnectionState.done) {
          return const Text(
            'Unable to load your booking. Reopen ride details to retry.',
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final my = snapshot.data;
        final full = ride.seatsRemaining == 0;
        final joiningClosed =
            ride.isPreStart &&
            !ride.departureAt.isAfter(
              DateTime.now().add(const Duration(minutes: 5)),
            );

        if (my == null || my.status == 'cancelled' || my.status == 'rejected') {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.event_seat_outlined),
                label: Text(
                  !ride.isPreStart
                      ? 'Joining unavailable'
                      : joiningClosed
                      ? 'Joining closed'
                      : full
                      ? 'Ride full'
                      : 'Join 1 seat',
                ),
                onPressed: (isBusy || !ride.canJoin(DateTime.now()))
                    ? null
                    : onRequestSeats,
                style: FilledButton.styleFrom(
                  backgroundColor: context.khidma.actionSurface,
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (joiningClosed) ...[
                const SizedBox(height: 8),
                const Text('Joining closes 5 minutes before departure.'),
              ],
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (CampusService.enabled)
              Align(
                alignment: Alignment.centerRight,
                child: CampusPrivateShareButton(kind: 'carpool', id: my.id),
              ),
            if (CampusService.enabled && ride.status == 'completed')
              TransactionReviewCard(kind: 'carpool', sourceId: my.id),
            if (my.status == 'pending')
              _banner(
                Icons.hourglass_top_rounded,
                Colors.orange,
                'Request pending',
                'This booking has not been confirmed.',
              ),
            if (my.status == 'rejected' || my.status == 'cancelled')
              _banner(
                Icons.cancel_outlined,
                Colors.red,
                my.status == 'rejected'
                    ? 'Request rejected'
                    : 'Request cancelled',
                'You can find another ride.',
              ),
            if (my.status == 'accepted' || my.status == 'completed') ...[
              _banner(
                ride.status == 'cancelled'
                    ? Icons.cancel_outlined
                    : Icons.check_circle_outline,
                ride.status == 'cancelled' ? Colors.red : Colors.green,
                ride.journeyStatus(my.status) == 'completed'
                    ? 'Journey completed'
                    : ride.status == 'in_progress'
                    ? 'Trip in progress'
                    : ride.status == 'cancelled'
                    ? 'Ride cancelled'
                    : 'Seat confirmed',
                ride.isFinished
                    ? 'You can view this journey in your history.'
                    : ride.status == 'in_progress'
                    ? 'Your journey is underway.'
                    : 'You have joined this ride. Be ready for pickup.',
              ),
              const SizedBox(height: 12),
              if (!ride.isFinished)
                LiveDriverDistanceCard(
                  driverId: ride.driverId,
                  targetLat: ride.status == 'in_progress'
                      ? ride.destinationLat
                      : ride.pickupLat,
                  targetLng: ride.status == 'in_progress'
                      ? ride.destinationLng
                      : ride.pickupLng,
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Chat with driver'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () async {
                  final driver = await profileService.getProfile(ride.driverId);
                  if (context.mounted) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CarpoolChatPage(
                          bookingId: my.id,
                          otherPartyName: driver?.name ?? 'Driver',
                          otherPartyId: ride.driverId,
                        ),
                      ),
                    );
                  }
                },
              ),
              if (my.paymentStatus != 'paid' && ride.status != 'cancelled') ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  icon: const Icon(Icons.payment),
                  label: const Text('Pay now'),
                  onPressed: isBusy ? null : () => onPayNow(my),
                  style: FilledButton.styleFrom(
                    backgroundColor: context.khidma.actionSurface,
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (!ride.isFinished)
                SosButton(referenceType: 'carpool_ride', referenceId: ride.id),
              const SizedBox(height: 12),
              if (my.paymentStatus == 'paid')
                _banner(
                  Icons.receipt_long_outlined,
                  Colors.orange,
                  'Payment completed',
                  'For cancellations and refunds, contact Khidma support.',
                )
              else if (ride.canLeave(
                my.status,
                my.paymentStatus,
                DateTime.now(),
              ))
                OutlinedButton.icon(
                  icon: const Icon(Icons.logout_rounded, color: Colors.red),
                  label: const Text(
                    'Leave carpool',
                    style: TextStyle(color: Colors.red),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: isBusy ? null : () => onLeaveRide(my),
                )
              else if (!ride.isFinished && my.paymentStatus != 'paid')
                _banner(
                  Icons.lock_clock_outlined,
                  Colors.orange,
                  'Cancellation closed',
                  'Cancellation closes one hour before departure and remains closed once the trip starts.',
                ),
            ],
          ],
        );
      },
    );
  }
}
