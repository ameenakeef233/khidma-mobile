import 'package:flutter/material.dart';

import '../models/transport_booking.dart';
import '../pages/booking_detail_page.dart';
import '../services/booking_service.dart';
import 'khidma_design.dart';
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
                  color: context.khidma.ink,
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
              color: context.khidma.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Complete or cancel your current booking before making a new transport booking.',
            style: TextStyle(color: context.khidma.mutedInk, height: 1.45),
          ),
          const SizedBox(height: 18),
          PassengerTripCard(booking: booking),
        ],
      ),
    );
  }
}

class PassengerTripCard extends StatelessWidget {
  const PassengerTripCard({super.key, required this.booking});
  final TransportBooking booking;
  @override
  Widget build(BuildContext context) => TripCardShell(
    title: booking.progressTitle,
    color: statusColorOf(booking.status),
    fare: booking.fare,
    status: booking.status,
    pickup: booking.pickupName,
    destination: booking.destinationName,
    personId: booking.driverId,
    personSubtitle: 'Your driver',
    serviceIcon: Icons.directions_car_outlined,
    serviceLabel: 'Private Ride transportation',
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            BookingDetailPage(bookingId: booking.id, isDriver: false),
      ),
    ),
  );
}
