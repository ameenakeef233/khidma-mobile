import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/transport_booking.dart';
import '../pages/booking_detail_page.dart';
import '../services/booking_service.dart';
import 'app_overlay.dart';
import 'navigate_button.dart';
import 'trip_ui.dart';

class DriverTripJobCard extends StatefulWidget {
  const DriverTripJobCard({super.key, required this.booking});
  final TransportBooking booking;

  @override
  State<DriverTripJobCard> createState() => DriverTripJobCardState();
}

class DriverTripJobCardState extends State<DriverTripJobCard> {
  final _service = BookingService();
  bool _busy = false;

  Future<void> _advance() async {
    if (_busy) return;
    final b = widget.booking;
    if (Supabase.instance.client.auth.currentUser?.id != b.driverId ||
        !{'accepted', 'in_progress'}.contains(b.status)) {
      return;
    }
    final starting = b.status == 'accepted';
    setState(() => _busy = true);

    try {
      if (!starting) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Complete trip?'),
            content: const Text(
              'Make sure the passenger has arrived at the destination.',
            ),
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
        if (ok != true || !mounted) return;
      }
      if (starting) {
        await _service.startTrip(b.id);
        await AppOverlay.success(
          'Trip started',
          'The trip is now in progress.',
        );
      } else {
        await _service.completeTrip(b.id);
        await AppOverlay.success(
          'Trip completed',
          'The booking has been completed.',
        );
      }
    } on BookingException catch (e) {
      if (mounted) AppOverlay.error('Could not update trip', e.message);
    } catch (_) {
      if (mounted)
        AppOverlay.error('Could not update trip', 'Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final starting = b.status == 'accepted';
    final authorized =
        Supabase.instance.client.auth.currentUser?.id == b.driverId;

    return TripCardShell(
      title: starting ? 'Head to pickup' : 'On the way',
      color: starting ? Colors.green : kBlue,
      fare: b.fare,
      status: b.status,
      pickup: b.pickupName,
      destination: b.destinationName,
      personId: b.riderId,
      personSubtitle: 'Passenger',
      serviceIcon: Icons.directions_car_outlined,
      serviceLabel: 'Solo transportation job',
      extra: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [StatusChip(b.status), StatusChip(b.paymentStatus)],
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BookingDetailPage(bookingId: b.id, isDriver: true),
        ),
      ),
      actions: Column(
        children: [
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    BookingDetailPage(bookingId: b.id, isDriver: true),
              ),
            ),
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('View Details'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
            ),
          ),
          const SizedBox(height: 10),
          NavigateButton(booking: b),
          if (authorized && {'accepted', 'in_progress'}.contains(b.status)) ...[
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
        ],
      ),
    );
  }
}
