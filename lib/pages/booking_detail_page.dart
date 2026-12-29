import '../widgets/destination_remark.dart';
import '../widgets/activity_details.dart';
import 'payment_review_page.dart';
import '../widgets/transaction_review.dart';
import '../widgets/job_handoff_widgets.dart';
import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';
import 'campus_private_share_page.dart';
import '../services/campus_service.dart';

import 'package:flutter/material.dart';

import '../services/payment_service.dart';
import '../models/transport_booking.dart';
import '../services/booking_service.dart';
import '../services/profile_service.dart';
import 'chat_page.dart';
import '../widgets/driver_location_broadcaster.dart';
import '../widgets/live_driver_distance_card.dart';
import '../widgets/activity_location_card.dart';
import '../widgets/sos_button.dart';
import '../widgets/khidma_design.dart';
import '../widgets/trip_ui.dart';
import '../widgets/navigate_button.dart';
import '../widgets/driver_vehicle_card.dart';
import '../widgets/app_overlay.dart';

class BookingDetailPage extends StatefulWidget {
  const BookingDetailPage({
    super.key,
    required this.bookingId,
    required this.isDriver,
    this.service,
  });

  final String bookingId;
  final bool isDriver;
  final BookingService? service;

  @override
  State<BookingDetailPage> createState() => _BookingDetailPageState();
}

class _BookingDetailPageState extends State<BookingDetailPage> {
  late final _bookingService = widget.service ?? BookingService();
  final _profileService = ProfileService();
  final _paymentService = PaymentService();
  bool _isMarkingPaid = false;
  bool _isPaying = false;
  bool _cancelling = false;
  late Stream<TransportBooking?> _bookingStream = _bookingService.watchBooking(
    widget.bookingId,
  );

  Future<void> _payNow(TransportBooking booking) async {
    if (_isPaying || _isMarkingPaid) return;
    setState(() => _isPaying = true);
    try {
      final opened = await reviewPayment(
        context,
        loadQuote: () => _paymentService.getTransportQuote(booking.id),
        onConfirm: (quote) async => openPaymentUrl(
          await _paymentService.createTransportPaymentUrl(
            booking.id,
            reviewedTotal: quote.total,
          ),
        ),
      );
      if (!opened) return;
    } on PaymentException catch (error) {
      if (mounted) {
        await AppOverlay.error('Payment failed', error.message);
      }
    } finally {
      if (mounted) setState(() => _isPaying = false);
    }
  }

  Future<void> _markAsPaid(String bookingId) async {
    if (_isPaying || _isMarkingPaid) return;
    setState(() => _isMarkingPaid = true);
    try {
      await AppOverlay.run('Updating payment status...', () async {
        await _bookingService.markAsPaid(bookingId);
      });
      if (mounted) {
        await AppOverlay.success('Payment updated', 'Booking marked as paid.');
      }
    } on BookingException catch (error) {
      if (mounted) {
        await AppOverlay.error('Payment update failed', error.message);
      }
    } finally {
      if (mounted) setState(() => _isMarkingPaid = false);
    }
  }

  Future<void> _cancel(TransportBooking booking) async {
    if (_cancelling || _advancing) return;
    setState(() => _cancelling = true);
    try {
      final accepted = booking.status == 'accepted';
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel booking?'),
          content: Text(
            accepted
                ? 'The driver is heading to pickup. Cancel anyway?'
                : 'We will stop looking for a driver.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep booking'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Yes, cancel'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      await AppOverlay.run('Cancelling booking...', () async {
        await _bookingService.cancelBooking(booking.id);
      });
      if (mounted) {
        await AppOverlay.success(
          'Booking cancelled',
          'Your booking has been cancelled.',
        );
        if (mounted) Navigator.pop(context);
      }
    } on BookingException catch (error) {
      if (mounted) await AppOverlay.error('Cancellation failed', error.message);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  bool _advancing = false;

  Future<void> _advanceTrip(TransportBooking booking) async {
    if (booking.status == 'in_progress') return _completeTrip(booking.id);
    if (_advancing || _cancelling) return;
    setState(() => _advancing = true);
    try {
      await AppOverlay.run('Updating trip...', () async {
        switch (booking.pickupPhase) {
          case 'heading_to_pickup':
            await _bookingService.confirmPickup(booking.id);
          case 'picked_up':
            await _bookingService.startTrip(booking.id);
          default:
            await _bookingService.headToPickup(booking.id);
        }
      });
    } on BookingException catch (e) {
      if (mounted) await AppOverlay.error('Unable to update trip', e.message);
    } finally {
      if (mounted) setState(() => _advancing = false);
    }
  }

  Future<void> _completeTrip(String id) async {
    if (_advancing || _cancelling) return;
    setState(() => _advancing = true);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirm drop off?'),
          content: const Text(
            'Make sure the passenger has reached the destination.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Not yet'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Drop off & complete'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      await AppOverlay.run('Completing trip...', () async {
        await _bookingService.completeTrip(id);
      });
      if (mounted) {
        await AppOverlay.success('Trip completed', 'Your trip is complete.');
      }
    } on BookingException catch (e) {
      if (mounted) await AppOverlay.error('Unable to complete trip', e.message);
    } finally {
      if (mounted) setState(() => _advancing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<TransportBooking?>(
      stream: _bookingStream,
      builder: (context, snapshot) {
        final booking = snapshot.data;
        if (snapshot.hasError ||
            snapshot.connectionState == ConnectionState.done) {
          return Scaffold(
            appBar: AppBar(
              centerTitle: true,
              title: const Text('Private ride details'),
            ),
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Unable to load booking.'),
                  TextButton(
                    onPressed: () => setState(() {
                      _bookingStream = _bookingService.watchBooking(
                        widget.bookingId,
                      );
                    }),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        if (booking == null) {
          return Scaffold(
            appBar: AppBar(
              centerTitle: true,
              title: const Text('Private ride details'),
            ),
            body: Center(
              child: snapshot.hasError
                  ? const Text('Unable to load booking. Please reconnect.')
                  : snapshot.connectionState == ConnectionState.waiting
                  ? const CircularProgressIndicator()
                  : const Text('Booking not found.'),
            ),
          );
        }

        final ownsJob =
            _bookingService.currentUserId != null &&
            booking.driverId == _bookingService.currentUserId;
        final status = booking.status;
        final otherPartyId = ownsJob ? booking.riderId : booking.driverId;
        final canSos = status == 'in_progress';
        final canCancel = !ownsJob && booking.canCancel;
        final needsPay =
            !ownsJob &&
            otherPartyId != null &&
            booking.paymentStatus != 'paid' &&
            status != 'cancelled';
        final driverMarkPay =
            ownsJob &&
            booking.paymentStatus != 'paid' &&
            ['accepted', 'in_progress', 'completed'].contains(status);
        final canStart = ownsJob && status == 'accepted';
        final canComplete = ownsJob && status == 'in_progress';

        final driverMode = AppModeService.currentMode == AppMode.driver;
        if (ownsJob != driverMode) {
          return ModeRestrictedPage(
            requiredMode: ownsJob ? AppMode.driver : AppMode.normal,
          );
        }
        final hasBar =
            canSos ||
            canCancel ||
            needsPay ||
            driverMarkPay ||
            canStart ||
            canComplete;
        final body = ActivityDetailBody(
          children: [
            ActivitySummaryCard(
              service: 'Private ride',
              id: booking.id,
              status: status,
              date: booking.scheduledAt,
            ),
            ActivityPersonHeader(
              key: const ValueKey('private-ride-person'),
              userId: otherPartyId,
              subtitle: ownsJob ? 'Passenger' : 'Driver',
              reputationRole: ownsJob ? 'passenger' : 'driver',
            ),
            if (!ownsJob && booking.driverId != null)
              TripVehicleCard(
                key: ValueKey((booking.id, booking.driverId)),
                kind: 'transport',
                tripId: booking.id,
              ),
            if (booking.driverChangedAt != null && !ownsJob)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: DriverChangedNotice(),
              ),
            ActivityLocationCard(
              pickupName: booking.pickupName,
              destinationName: booking.destinationName,
              pickup: activityLocation(
                booking.pickupName,
                booking.pickupLat,
                booking.pickupLng,
              ),
              destination: activityLocation(
                booking.destinationName,
                booking.destinationLat,
                booking.destinationLng,
              ),
            ),
            if (booking.destinationRemark?.trim().isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: DestinationRemark(remark: booking.destinationRemark),
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ActivityFacts(
                  rows: [
                    (
                      label: 'Distance',
                      value: '${booking.distanceKm.toStringAsFixed(1)} km',
                    ),
                  ],
                ),
                if (status != 'cancelled') ...[
                  const Divider(height: 32),
                  Text(
                    booking.progressTitle,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: context.khidma.ink,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TripStepper(
                    status: status,
                    labels: const [
                      'Booked',
                      'To pickup',
                      'Picked up',
                      'To destination',
                      'Done',
                    ],
                    currentStep: status == 'completed'
                        ? 4
                        : status == 'in_progress'
                        ? 3
                        : booking.pickupPhase == 'picked_up'
                        ? 2
                        : booking.pickupPhase == 'heading_to_pickup'
                        ? 1
                        : 0,
                  ),
                ],
              ],
            ),
            const Divider(height: 40),
            if (!ownsJob &&
                status == 'accepted' &&
                booking.pickupPhase != 'picked_up' &&
                otherPartyId != null) ...[
              LiveDriverDistanceCard(
                driverId: otherPartyId,
                targetLat: booking.pickupLat,
                targetLng: booking.pickupLng,
              ),
              const SizedBox(height: 20),
            ],
            ActivityPaymentCard(
              flat: true,
              amount: booking.fare,
              status: booking.paymentStatus,
              method: booking.paymentMethod == 'toyyibpay'
                  ? 'ToyyibPay'
                  : booking.paymentMethod == 'cash'
                  ? 'Cash'
                  : 'Not recorded',
            ),
            if (hasBar || otherPartyId != null) ...[
              const Divider(height: 40),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (otherPartyId != null) ...[
                    OutlinedButton.icon(
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: Text(
                        ownsJob ? 'Chat with passenger' : 'Chat with driver',
                      ),
                      onPressed: () async {
                        final profile = await _profileService.getProfile(
                          otherPartyId,
                        );
                        if (!context.mounted) return;
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChatPage(
                              bookingId: booking.id,
                              otherPartyName: profile?.name ?? 'User',
                              otherPartyId: otherPartyId,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (ownsJob &&
                      status == 'accepted' &&
                      (booking.paymentStatus == 'unpaid' ||
                          booking.paymentMethod == 'toyyibpay')) ...[
                    JobHandoffButton(kind: 'transport', jobId: booking.id),
                    const SizedBox(height: 12),
                  ],
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (ownsJob &&
                          (status == 'accepted' ||
                              status == 'in_progress')) ...[
                        NavigateButton(booking: booking),
                        const SizedBox(height: 10),
                      ],
                      if (canStart || canComplete) ...[
                        FilledButton.icon(
                          icon: _advancing
                              ? SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: context.khidma.card,
                                  ),
                                )
                              : Icon(
                                  canStart
                                      ? Icons.play_arrow_rounded
                                      : Icons.flag_rounded,
                                ),
                          label: Text(booking.nextActionLabel),
                          onPressed: _advancing || _cancelling
                              ? null
                              : () => _advanceTrip(booking),
                          style: FilledButton.styleFrom(
                            backgroundColor: context.khidma.actionSurface,
                            minimumSize: const Size.fromHeight(54),
                            textStyle: const TextStyle(
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (needsPay)
                        FilledButton.icon(
                          icon: _isPaying
                              ? SizedBox(
                                  height: 16,
                                  width: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: context.khidma.card,
                                  ),
                                )
                              : const Icon(Icons.payment),
                          label: Text(_isPaying ? 'Opening...' : 'Pay now'),
                          onPressed: _isPaying ? null : () => _payNow(booking),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                          ),
                        ),
                      if (driverMarkPay)
                        FilledButton.icon(
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Mark as paid'),
                          onPressed: _isMarkingPaid
                              ? null
                              : () => _markAsPaid(booking.id),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                          ),
                        ),
                      if ((needsPay || driverMarkPay) && (canSos || canCancel))
                        const SizedBox(height: 10),
                      if (canSos || canCancel)
                        Row(
                          children: [
                            if (canSos)
                              Expanded(
                                child: SosButton(
                                  referenceType: 'transport_booking',
                                  referenceId: booking.id,
                                ),
                              ),
                            if (canSos && canCancel) const SizedBox(width: 10),
                            if (canCancel)
                              Expanded(
                                child: OutlinedButton.icon(
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.red,
                                  ),
                                  label: const Text(
                                    'Cancel',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(48),
                                  ),
                                  onPressed: () => _cancel(booking),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ],
            if (status == 'completed' && CampusService.enabled)
              TransactionReviewCard(kind: 'transport', sourceId: booking.id),
          ],
        );
        return Scaffold(
          backgroundColor: context.khidma.background,
          appBar: AppBar(
            centerTitle: true,
            title: const Text('Private ride details'),
            actions: [
              if (CampusService.enabled)
                CampusPrivateShareButton(kind: 'solo', id: widget.bookingId),
            ],
          ),
          body: DriverLocationBroadcaster(
            enabled: ownsJob && {'accepted', 'in_progress'}.contains(status),
            child: body,
          ),
        );
      },
    );
  }
}
