import 'package:flutter/material.dart';

import '../models/carpool_booking.dart';
import '../models/carpool_ride.dart';
import '../models/transport_booking.dart';
import '../services/booking_service.dart';
import '../services/carpool_service.dart';
import 'active_service_cards.dart';
import 'active_trip_card.dart';
import 'khidma_design.dart';
import 'service_state.dart';

/// Recover the current journey before presenting another transport booking flow.
class PassengerJourneyGate extends StatefulWidget {
  const PassengerJourneyGate({
    super.key,
    required this.builder,
    this.bookingService,
    this.carpoolService,
  });
  final Widget Function(BuildContext, TransportBooking?) builder;
  final BookingService? bookingService;
  final CarpoolService? carpoolService;
  @override
  State<PassengerJourneyGate> createState() => _PassengerJourneyGateState();
}

class _PassengerJourneyGateState extends State<PassengerJourneyGate> {
  late final _solo = widget.bookingService ?? BookingService();
  late final _carpool = widget.carpoolService ?? CarpoolService();
  late Stream<List<TransportBooking>> _soloStream = _solo
      .watchMyBookingsAsRider();
  late Stream<List<CarpoolBooking>> _bookings = _carpool
      .watchMyBookingsAsRider();
  final Map<String, Stream<CarpoolRide?>> _rides = {};
  void _retry() => setState(() {
    _soloStream = _solo.watchMyBookingsAsRider();
    _bookings = _carpool.watchMyBookingsAsRider();
    _rides.clear();
  });
  Widget _error() => ServiceState(
    icon: Icons.wifi_off_outlined,
    title: 'Unable to check your current trip',
    message:
        'Retry before starting another booking. Your existing journey stays saved.',
    actionLabel: 'Retry',
    onAction: _retry,
  );
  Widget _carpoolAt(List<CarpoolBooking> bookings, int index) {
    if (index >= bookings.length) return widget.builder(context, null);
    final booking = bookings[index];
    return StreamBuilder<CarpoolRide?>(
      key: ValueKey(booking.rideId),
      stream: _rides.putIfAbsent(
        booking.rideId,
        () => _carpool.watchRide(booking.rideId),
      ),
      builder: (context, snapshot) {
        if (snapshot.hasError ||
            (snapshot.connectionState == ConnectionState.done &&
                !snapshot.hasData)) {
          return _error();
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final ride = snapshot.data;
        if (ride == null) return _error();
        if (ride.isFinished) return _carpoolAt(bookings, index + 1);
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Your carpool is already reserved',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: context.khidma.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Continue your current journey before making another transport booking.',
              style: TextStyle(color: context.khidma.mutedInk, height: 1.5),
            ),
            const SizedBox(height: 20),
            ActiveCarpoolBookingCard(booking: booking, ride: ride),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<TransportBooking>>(
    stream: _soloStream,
    builder: (context, snapshot) {
      if (snapshot.hasError ||
          (snapshot.connectionState == ConnectionState.done &&
              !snapshot.hasData)) {
        return _error();
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final active = snapshot.data!
          .where((b) => activeTransportStatuses.contains(b.status))
          .firstOrNull;
      if (active != null) return widget.builder(context, active);
      return StreamBuilder<List<CarpoolBooking>>(
        stream: _bookings,
        builder: (context, snapshot) {
          if (snapshot.hasError ||
              (snapshot.connectionState == ConnectionState.done &&
                  !snapshot.hasData)) {
            return _error();
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _carpoolAt(
            snapshot.data!
                .where((b) => b.status == 'accepted' || b.status == 'pending')
                .toList(),
            0,
          );
        },
      );
    },
  );
}
