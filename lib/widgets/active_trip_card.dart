import 'package:flutter/material.dart';

import '../models/transport_booking.dart';
import '../pages/finding_driver_page.dart';
import '../services/booking_service.dart';
import 'khidma_design.dart';
import 'app_overlay.dart';
import 'live_driver_distance_card.dart';
import 'sos_button.dart';
import 'trip_ui.dart';

const activeTransportStatuses = {'finding_driver', 'accepted', 'in_progress'};

class ActiveTripSection extends StatefulWidget {
  const ActiveTripSection({super.key});

  @override
  State<ActiveTripSection> createState() => _ActiveTripSectionState();
}

class _ActiveTripSectionState extends State<ActiveTripSection> {
  late final Stream<List<TransportBooking>> _stream = BookingService()
      .watchMyBookingsAsRider();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TransportBooking>>(
      stream: _stream,
      builder: (context, snapshot) {
        final active = (snapshot.data ?? [])
            .where((b) => activeTransportStatuses.contains(b.status))
            .toList();
        if (active.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Active trip',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: KhidmaColors.ink,
                ),
              ),
              const SizedBox(height: 10),
              ...active.map((b) => PassengerTripCard(booking: b)),
            ],
          ),
        );
      },
    );
  }
}

class ActiveTripLockView extends StatelessWidget {
  const ActiveTripLockView({super.key, required this.booking});

  final TransportBooking booking;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
        children: [
          Text(
            'Your active trip',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
              color: KhidmaColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Complete or cancel your current booking before making a new transport booking.',
            style: TextStyle(color: KhidmaColors.mutedInk, height: 1.45),
          ),
          const SizedBox(height: 18),
          PassengerTripCard(booking: booking),
        ],
      ),
    );
  }
}

class _TripOngoingNotice extends StatelessWidget {
  const _TripOngoingNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KhidmaColors.softGreen,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Row(
        children: [
          Icon(Icons.route_rounded, color: KhidmaColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Your trip is in progress. This card will remain until the driver completes the trip.',
              style: TextStyle(
                color: KhidmaColors.ink,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PassengerTripCard extends StatelessWidget {
  const PassengerTripCard({super.key, required this.booking});
  final TransportBooking booking;

  Future<void> _cancel(BuildContext context) async {
    final accepted = booking.status == 'accepted';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel booking?'),
        content: Text(
          accepted
              ? 'The driver is on the way. Cancel anyway?'
              : 'We will stop looking for a driver.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep booking'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Yes, cancel'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await BookingService().cancelBooking(booking.id);
      if (context.mounted) {
        await AppOverlay.success(
          'Booking cancelled',
          'Your transport booking has been cancelled.',
        );
      }
    } on BookingException catch (e) {
      if (context.mounted)
        AppOverlay.error('Could not cancel booking', e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = booking.status;
    final canSos = status == 'in_progress';
    final canCancel = status == 'finding_driver' || status == 'accepted';

    late final String title;
    late final Color color;
    switch (status) {
      case 'accepted':
        title = 'Driver is on the way';
        color = Colors.green;
        break;
      case 'in_progress':
        title = 'On the way';
        color = kBlue;
        break;
      default:
        title = 'Finding a driver...';
        color = Colors.orange;
    }

    return TripCardShell(
      title: title,
      color: color,
      fare: booking.fare,
      status: status,
      pickup: booking.pickupName,
      destination: booking.destinationName,
      personId: booking.driverId,
      personSubtitle: 'Your driver',
      serviceIcon: Icons.directions_car_outlined,
      serviceLabel: 'Solo transportation',
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FindingDriverPage(bookingId: booking.id),
        ),
      ),
      extra: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [StatusChip(status), StatusChip(booking.paymentStatus)],
          ),
          if (status == 'accepted' && booking.driverId != null) ...[
            const SizedBox(height: 10),
            LiveDriverDistanceCard(
              driverId: booking.driverId!,
              targetLat: booking.pickupLat,
              targetLng: booking.pickupLng,
            ),
          ],
          if (status == 'in_progress') ...[
            const SizedBox(height: 10),
            const _TripOngoingNotice(),
          ],
        ],
      ),
      actions: Column(
        children: [
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => FindingDriverPage(bookingId: booking.id),
              ),
            ),
            icon: const Icon(Icons.route_outlined),
            label: const Text('View / Track'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
            ),
          ),
          if (canSos || canCancel) ...[
            const SizedBox(height: 10),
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
                    child: OutlinedButton(
                      onPressed: () => _cancel(context),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
