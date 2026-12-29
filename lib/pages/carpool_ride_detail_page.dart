import '../widgets/community_identity.dart';
import '../widgets/rated_profile_name.dart';
import '../widgets/service_state.dart';
import 'public_profile_page.dart';
import '../widgets/destination_remark.dart';
import '../widgets/radar_public_place_fields.dart';
import '../widgets/navigate_button.dart';
import '../widgets/activity_location_card.dart';
import '../widgets/activity_details.dart';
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
import '../widgets/driver_vehicle_card.dart';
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
  CarpoolRide? _renderedRide;
  CarpoolBooking? _renderedBooking;
  Timer? _joinCutoffTimer;
  Stream<CarpoolBooking?>? _passengerBookingStream;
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

  Future<void> _share() async {
    final ride = _renderedRide;
    final booking = _renderedBooking;
    final isDriver = ride != null && ride.driverId == _myId;
    final shareBooking =
        booking != null && !{'cancelled', 'rejected'}.contains(booking.status);
    final resource = SharedResource('carpool', widget.rideId);
    if (!isDriver && !shareBooking) {
      await showCampusShare(context, resource);
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.ios_share_rounded),
                title: const Text('Share ride'),
                subtitle: const Text('Send this ride to a person or group'),
                onTap: () => Navigator.pop(context, 'ride'),
              ),
              if (shareBooking)
                ListTile(
                  leading: const Icon(Icons.lock_outline_rounded),
                  title: const Text('Share booking status'),
                  subtitle: const Text(
                    'Share your status or receipt privately',
                  ),
                  onTap: () => Navigator.pop(context, 'booking'),
                ),
              if (isDriver)
                ListTile(
                  leading: const Icon(Icons.add_location_alt_outlined),
                  title: const Text('Live Radar visibility'),
                  subtitle: const Text('Manage your destination on the map'),
                  onTap: () => Navigator.pop(context, 'radar'),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'ride':
        await showCampusShare(context, resource);
      case 'booking':
        await Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) =>
                CampusPrivateSharePage(kind: 'carpool', id: booking!.id),
          ),
        );
      case 'radar':
        await manageRadarPublicPlaces(context, 'carpool', widget.rideId);
    }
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
        centerTitle: true,
        title: const Text('Carpool details'),
        actions: [
          if (CampusService.enabled)
            IconButton(
              tooltip: 'Share ride',
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: _share,
            ),
        ],
      ),
      body: StreamBuilder<CarpoolRide?>(
        stream: _rideStream,
        builder: (context, rideSnapshot) {
          final ride = rideSnapshot.data;
          _renderedRide = ride;
          if (ride == null || rideSnapshot.hasError) _renderedBooking = null;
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
          Widget contentFor(CarpoolBooking? passenger) => ActivityDetailBody(
            children: [
              ActivitySummaryCard(
                service: 'Carpool',
                id: ride.id,
                status: passenger == null
                    ? ride.status
                    : ride.journeyStatus(passenger.status),
                date: ride.departureAt,
              ),
              ActivityPersonHeader(
                key: const ValueKey('carpool-driver'),
                userId: ride.driverId,
                subtitle: isDriverOfRide ? 'You are driving' : 'Driver',
              ),
              if (!isDriverOfRide &&
                  ride.status != 'cancelled' &&
                  ['accepted', 'completed'].contains(passenger?.status))
                TripVehicleCard(
                  key: ValueKey((ride.id, ride.driverId)),
                  kind: 'carpool',
                  tripId: ride.id,
                ),
              if (ride.driverChangedAt != null && !isDriverOfRide)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: DriverChangedNotice(),
                ),
              ActivityLocationCard(
                pickupName: ride.pickupName,
                destinationName: ride.destinationName,
                pickup: activityLocation(
                  ride.pickupName,
                  ride.pickupLat,
                  ride.pickupLng,
                ),
                destination: activityLocation(
                  ride.destinationName,
                  ride.destinationLat,
                  ride.destinationLng,
                ),
              ),
              if (ride.notes?.trim().isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: DestinationRemark(remark: ride.notes),
                ),
              _CarpoolRideFacts(ride: ride, passenger: passenger),
              const Divider(height: 40),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isDriverOfRide &&
                      JobNavigationTarget.carpool(ride) != null) ...[
                    JobNavigateButton(
                      target: JobNavigationTarget.carpool(ride),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (isDriverOfRide && ride.isPreStart) ...[
                    JobHandoffButton(kind: 'carpool', jobId: ride.id),
                    const SizedBox(height: 12),
                  ],
                  if (isDriverOfRide) ...[
                    if (ride.canStart || ride.canComplete) ...[
                      FilledButton.icon(
                        icon: Icon(
                          ride.canStart
                              ? Icons.play_arrow
                              : Icons.flag_outlined,
                        ),
                        label: Text(
                          ride.canStart ? 'Start trip' : 'Complete trip',
                        ),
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
                                            () => _carpoolService.cancelRide(
                                              ride.id,
                                            ),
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
                                  builder: (_) =>
                                      EditCarpoolRidePage(ride: ride),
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
                      booking: passenger,
                      ride: ride,
                      carpoolService: _carpoolService,
                      profileService: _profileService,
                      isBusy: _isBusy,
                      onRequestSeats: () => _requestSeats(ride),
                      onLeaveRide: (booking) => _leaveRide(booking, ride),
                      onPayNow: (booking) => _payNow(booking, ride),
                    ),
                ],
              ),
            ],
          );
          if (isDriverOfRide) _renderedBooking = null;
          final Widget content = isDriverOfRide
              ? contentFor(null)
              : StreamBuilder<CarpoolBooking?>(
                  stream: _passengerBookingStream ??= _carpoolService
                      .watchMyBookingForRide(ride.id),
                  builder: (context, snapshot) {
                    _renderedBooking = snapshot.hasError ? null : snapshot.data;
                    if (snapshot.hasError)
                      return Center(
                        child: TextButton(
                          onPressed: () => setState(
                            () => _passengerBookingStream = _carpoolService
                                .watchMyBookingForRide(ride.id),
                          ),
                          child: const Text('Unable to load booking. Retry'),
                        ),
                      );
                    if (snapshot.connectionState == ConnectionState.waiting)
                      return const Center(child: CircularProgressIndicator());
                    return contentFor(snapshot.data);
                  },
                );

          return isDriverOfRide && !ride.isFinished
              ? DriverLocationBroadcaster(child: content)
              : content;
        },
      ),
    );
  }
}

class _CarpoolRideFacts extends StatelessWidget {
  const _CarpoolRideFacts({required this.ride, required this.passenger});
  final CarpoolRide ride;
  final CarpoolBooking? passenger;

  @override
  Widget build(BuildContext context) {
    final joined = ride.totalSeats - ride.seatsRemaining;
    final amount = ride.pricePerSeat * (passenger?.seatsRequested ?? 1);
    final seats = passenger?.seatsRequested ?? 1;
    final paid = passenger?.paymentStatus == 'paid';
    return Column(
      key: const ValueKey('carpool-ride-facts'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              ride.isFinished
                  ? 'Seats booked'
                  : '${ride.seatsRemaining} seat${ride.seatsRemaining == 1 ? '' : 's'} available',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: context.khidma.ink,
              ),
            ),
            Text(
              '$joined / ${ride.totalSeats} booked',
              style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SeatMeter(joined: joined, total: ride.totalSeats),
        const SizedBox(height: 24),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              passenger == null
                  ? 'Price per seat'
                  : '$seats seat${seats == 1 ? '' : 's'} · Total',
              style: TextStyle(fontSize: 14, color: context.khidma.mutedInk),
            ),
            Text(
              'RM ${amount.toStringAsFixed(2)}',
              key: const ValueKey('carpool-fare'),
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -.7,
                color: context.khidma.ink,
              ),
            ),
          ],
        ),
        if (passenger != null) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Payment',
                style: TextStyle(fontSize: 13, color: context.khidma.mutedInk),
              ),
              Text(
                activityPaymentLabel(passenger!.paymentStatus),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: paid ? const Color(0xFF2C8757) : context.khidma.ink,
                ),
              ),
            ],
          ),
          if (paid)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'For cancellation or refund assistance, contact KHIDMA support.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: context.khidma.mutedInk,
                ),
              ),
            ),
        ] else if (ride.driverId ==
            Supabase.instance.client.auth.currentUser?.id)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Each passenger pays for their own seat.',
              style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
            ),
          ),
      ],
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
  final Future<void> Function(String) onMarkPaid;

  @override
  Widget build(
    BuildContext context,
  ) => RecoverableStreamBuilder<List<CarpoolBooking>>(
    createStream: () => carpoolService.watchBookingsForRide(rideId),
    errorMessage: 'Couldn’t load passengers. Try again to refresh this list.',
    builder: (context, snapshot) {
      if (!snapshot.hasData)
        return const Center(child: CircularProgressIndicator());
      final bookings = snapshot.data!
          .where((b) => b.status == 'accepted' || b.status == 'completed')
          .toList();
      final seats = bookings.fold<int>(
        0,
        (total, booking) => total + booking.seatsRequested,
      );
      return Column(
        key: const ValueKey('carpool-passengers'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Passengers',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: context.khidma.softGreen,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${bookings.length}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.khidma.accent,
                  ),
                ),
              ),
            ],
          ),
          if (bookings.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 8),
              child: Text(
                '$seats ${seats == 1 ? 'seat' : 'seats'} booked',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: context.khidma.mutedInk,
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (bookings.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Row(
                children: [
                  Icon(
                    Icons.person_add_alt_outlined,
                    size: 22,
                    color: context.khidma.mutedInk,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'No passengers have joined yet.',
                      style: TextStyle(
                        color: context.khidma.mutedInk,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (final (index, booking) in bookings.indexed) ...[
            if (index > 0) const Divider(height: 1, indent: 54),
            _CarpoolPassengerRow(
              key: ValueKey('passenger-${booking.id}'),
              booking: booking,
              completed: completed,
              profiles: profileService,
              onMarkPaid: onMarkPaid,
            ),
          ],
        ],
      );
    },
  );
}

class _CarpoolPassengerRow extends StatefulWidget {
  const _CarpoolPassengerRow({
    super.key,
    required this.booking,
    required this.completed,
    required this.profiles,
    required this.onMarkPaid,
  });
  final CarpoolBooking booking;
  final bool completed;
  final ProfileService profiles;
  final Future<void> Function(String) onMarkPaid;
  @override
  State<_CarpoolPassengerRow> createState() => _CarpoolPassengerRowState();
}

class _CarpoolPassengerRowState extends State<_CarpoolPassengerRow> {
  late Future<ProfileInfo?> profile = widget.profiles.getProfile(
    widget.booking.riderId,
  );
  bool paying = false;
  @override
  void didUpdateWidget(covariant _CarpoolPassengerRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.booking.riderId != widget.booking.riderId ||
        oldWidget.profiles != widget.profiles) {
      profile = widget.profiles.getProfile(widget.booking.riderId);
    }
  }

  Future<void> markPaid() async {
    if (paying) return;
    setState(() => paying = true);
    try {
      await widget.onMarkPaid(widget.booking.id);
    } finally {
      if (mounted) setState(() => paying = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ProfileInfo?>(
    future: profile,
    builder: (context, snapshot) {
      final booking = widget.booking;
      final name = snapshot.data?.name.trim();
      final displayName = name?.isNotEmpty == true ? name! : 'Passenger';
      final paid = booking.paymentStatus == 'paid';
      final paymentColor = paid
          ? (context.khidma.dark
                ? const Color(0xFF8ED5AB)
                : const Color(0xFF2C8757))
          : context.khidma.accent;
      void openProfile() => openPublicProfile(context, booking.riderId);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  button: true,
                  label: 'View $displayName’s profile',
                  excludeSemantics: true,
                  child: InkResponse(
                    key: ValueKey('passenger-avatar-${booking.id}'),
                    onTap: openProfile,
                    customBorder: const CircleBorder(),
                    child: SizedBox.square(
                      dimension: 44,
                      child: Center(
                        child: CommunityAvatar(
                          name: displayName,
                          url: snapshot.data?.avatarUrl,
                          radius: 20,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RatedProfileName(
                        key: ValueKey('passenger-name-${booking.id}'),
                        userId: booking.riderId,
                        role: 'passenger',
                        name: displayName,
                        onOpen: openProfile,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${booking.seatsRequested} seat${booking.seatsRequested == 1 ? '' : 's'} booked',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.khidma.mutedInk,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  key: ValueKey('passenger-chat-${booking.id}'),
                  tooltip: 'Chat with $displayName',
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
                  style: IconButton.styleFrom(
                    backgroundColor: context.khidma.softGreen,
                    foregroundColor: context.khidma.primary,
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CarpoolChatPage(
                        bookingId: booking.id,
                        otherPartyName: displayName,
                        otherPartyId: booking.riderId,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 54, top: 10),
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: context.khidma.softGreen.withValues(alpha: .6),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      activityStatusLabel(booking.status),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: context.khidma.mutedInk,
                      ),
                    ),
                  ),
                  Container(
                    key: ValueKey('passenger-payment-${booking.id}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: paymentColor.withValues(alpha: .09),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          paid
                              ? Icons.check_circle_outline_rounded
                              : Icons.payments_outlined,
                          size: 14,
                          color: paymentColor,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          activityPaymentLabel(booking.paymentStatus),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: paymentColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (!paid)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: ValueKey('passenger-cash-${booking.id}'),
                  onPressed: paying ? null : markPaid,
                  icon: paying
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded, size: 16),
                  label: const Text(
                    'Mark cash as paid',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ),
            if (CampusService.enabled && widget.completed)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TransactionReviewCard(
                  kind: 'carpool',
                  sourceId: booking.id,
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _RiderRequestSection extends StatelessWidget {
  const _RiderRequestSection({
    required this.ride,
    required this.booking,
    required this.carpoolService,
    required this.profileService,
    required this.isBusy,
    required this.onRequestSeats,
    required this.onLeaveRide,
    required this.onPayNow,
  });

  final CarpoolRide ride;
  final CarpoolBooking? booking;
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
    final my = booking;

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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
            my.status == 'rejected' ? 'Request rejected' : 'Request cancelled',
            'You can find another ride.',
          ),
        if (my.status == 'accepted' || my.status == 'completed') ...[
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
          if (my.paymentStatus != 'paid' &&
              ride.canLeave(my.status, my.paymentStatus, DateTime.now()))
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
  }
}
