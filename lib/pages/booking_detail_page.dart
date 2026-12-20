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
import '../widgets/route_map.dart';
import '../models/selected_location.dart';
import '../widgets/sos_button.dart';
import '../widgets/khidma_design.dart';
import '../widgets/trip_ui.dart';
import '../widgets/navigate_button.dart';
import '../widgets/app_overlay.dart';

class BookingDetailPage extends StatefulWidget {
  const BookingDetailPage({
    super.key,
    required this.bookingId,
    required this.isDriver,
  });

  final String bookingId;
  final bool isDriver;

  @override
  State<BookingDetailPage> createState() => _BookingDetailPageState();
}

class _BookingDetailPageState extends State<BookingDetailPage> {
  final _bookingService = BookingService();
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

  String _formatDateTime(DateTime dt) {
    dt = dt.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    final minute = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year} · $hour12:$minute $period';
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
            appBar: AppBar(title: const Text('Booking details')),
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
            appBar: AppBar(title: const Text('Booking details')),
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

        String title;
        String sub;
        IconData icon;
        Color color;
        switch (status) {
          case 'accepted':
            title = booking.progressTitle;
            sub = switch (booking.pickupPhase) {
              'heading_to_pickup' => 'Please be ready at the pickup location.',
              'picked_up' =>
                'Pickup confirmed. Ready to head to the destination.',
              _ => 'Your driver will head to pickup shortly.',
            };
            icon = Icons.directions_car_filled_rounded;
            color = Colors.green;
            break;
          case 'in_progress':
            title = booking.progressTitle;
            sub = 'Your trip is in progress.';
            icon = Icons.route_rounded;
            color = kBlue;
            break;
          case 'completed':
            title = 'Trip completed';
            sub = 'Thank you for using Khidma.';
            icon = Icons.check_circle_rounded;
            color = Colors.green;
            break;
          case 'cancelled':
            title = 'Booking cancelled';
            sub = 'This trip has been cancelled.';
            icon = Icons.cancel_rounded;
            color = Colors.red;
            break;
          default:
            title = 'Finding a driver...';
            sub = 'We are looking for a driver for your trip.';
            icon = Icons.search_rounded;
            color = Colors.orange;
        }

        final driverMode = AppModeService.currentMode == AppMode.driver;
        if (ownsJob != driverMode) {
          return ModeRestrictedPage(
            requiredMode: ownsJob ? AppMode.driver : AppMode.normal,
          );
        }
        final body = DraggableScrollableSheet(
          initialChildSize: 0.52,
          minChildSize: 0.22,
          maxChildSize: 0.94,
          builder: (context, controller) => Container(
            decoration: BoxDecoration(
              color: context.khidma.background,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                const Center(
                  child: SizedBox(width: 36, child: Divider(thickness: 4)),
                ),
                if (status == 'completed' && CampusService.enabled)
                  TransactionReviewCard(
                    kind: 'transport',
                    sourceId: booking.id,
                  ),
                if (booking.driverChangedAt != null && !ownsJob)
                  const DriverChangedNotice(),
                if (ownsJob &&
                    booking.status == 'accepted' &&
                    booking.pickupPhase != 'picked_up' &&
                    (booking.paymentStatus == 'unpaid' ||
                        booking.paymentMethod == 'toyyibpay')) ...[
                  JobHandoffButton(kind: 'transport', jobId: booking.id),
                  const SizedBox(height: 12),
                ],
                // Status + stepper
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: context.khidma.card,
                    borderRadius: KhidmaLayout.cardRadius,
                    boxShadow: KhidmaLayout.cardShadow,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(icon, color: color),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 17,
                                    color: context.khidma.ink,
                                  ),
                                ),
                                Text(
                                  sub,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.khidma.mutedInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (status != 'cancelled') ...[
                        const SizedBox(height: 18),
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
                ),
                const SizedBox(height: 12),

                // Driver / passenger
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: context.khidma.card,
                    borderRadius: KhidmaLayout.cardRadius,
                    boxShadow: KhidmaLayout.cardShadow,
                  ),
                  child: otherPartyId == null
                      ? Row(
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Finding a driver...',
                              style: TextStyle(color: context.khidma.mutedInk),
                            ),
                          ],
                        )
                      : PersonChip(
                          userId: otherPartyId,
                          reputationRole: ownsJob ? 'passenger' : 'driver',
                          radius: 26,
                          subtitle: ownsJob ? 'Passenger' : 'Your driver',
                          trailing: IconButton.filledTonal(
                            icon: const Icon(Icons.chat_bubble_outline),
                            onPressed: () async {
                              final profile = await _profileService.getProfile(
                                otherPartyId,
                              );
                              if (context.mounted) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatPage(
                                      bookingId: booking.id,
                                      otherPartyName: profile?.name ?? 'User',
                                      otherPartyId: otherPartyId,
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                ),

                // Live jarak driver
                if (!ownsJob &&
                    status == 'accepted' &&
                    booking.pickupPhase != 'picked_up' &&
                    otherPartyId != null) ...[
                  const SizedBox(height: 12),
                  LiveDriverDistanceCard(
                    driverId: otherPartyId,
                    targetLat: booking.pickupLat,
                    targetLng: booking.pickupLng,
                  ),
                ],
                const SizedBox(height: 12),

                // Route + butiran
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: context.khidma.card,
                    borderRadius: KhidmaLayout.cardRadius,
                    boxShadow: KhidmaLayout.cardShadow,
                  ),
                  child: Column(
                    children: [
                      RouteBlock(
                        pickup: booking.pickupName,
                        destination: booking.destinationName,
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(height: 1),
                      ),
                      _row(
                        Icons.schedule,
                        'Pickup time',
                        _formatDateTime(booking.scheduledAt.toLocal()),
                      ),
                      _row(
                        Icons.straighten,
                        'Distance',
                        '${booking.distanceKm.toStringAsFixed(1)} km',
                      ),
                      _row(
                        Icons.account_balance_wallet_outlined,
                        'Payment',
                        booking.paymentStatus == 'paid' ? 'Paid ✓' : 'Unpaid',
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1),
                      ),
                      Row(
                        children: [
                          const Text(
                            'Fare',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          Text(
                            'RM ${booking.fare.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 20,
                              color: context.khidma.ink,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

        final hasBar =
            canSos ||
            canCancel ||
            needsPay ||
            driverMarkPay ||
            canStart ||
            canComplete;
        return Scaffold(
          backgroundColor: context.khidma.background,
          appBar: AppBar(
            title: const Text('Booking details'),
            actions: [
              if (CampusService.enabled)
                CampusPrivateShareButton(kind: 'solo', id: widget.bookingId),
            ],
          ),
          body: DriverLocationBroadcaster(
            enabled: ownsJob && {'accepted', 'in_progress'}.contains(status),
            child: LayoutBuilder(
              builder: (context, constraints) => Stack(
                children: [
                  Positioned.fill(
                    child: RouteMap(
                      padding: EdgeInsets.only(
                        bottom: constraints.maxHeight * 0.52,
                      ),
                      pickup: SelectedLocation(
                        placeId: '',
                        address: booking.pickupName,
                        name: booking.pickupName,
                        latitude: booking.pickupLat,
                        longitude: booking.pickupLng,
                      ),
                      destination:
                          booking.destinationLat == null ||
                              booking.destinationLng == null
                          ? null
                          : SelectedLocation(
                              placeId: '',
                              address: booking.destinationName,
                              name: booking.destinationName,
                              latitude: booking.destinationLat!,
                              longitude: booking.destinationLng!,
                            ),
                    ),
                  ),
                  body,
                ],
              ),
            ),
          ),
          bottomNavigationBar: !hasBar
              ? null
              : SafeArea(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    decoration: BoxDecoration(
                      color: context.khidma.card,
                      border: Border(top: BorderSide(color: Color(0xFFF0F2F1))),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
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
                              backgroundColor: canStart ? kBlue : kGreen,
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
                            label: Text(_isPaying ? 'Membuka...' : 'Pay now'),
                            onPressed: _isPaying
                                ? null
                                : () => _payNow(booking),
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
                        if ((needsPay || driverMarkPay) &&
                            (canSos || canCancel))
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
                              if (canSos && canCancel)
                                const SizedBox(width: 10),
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
                  ),
                ),
        );
      },
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: context.khidma.mutedInk),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(color: context.khidma.mutedInk)),
          const Spacer(),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: const TextStyle(color: Colors.grey)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
