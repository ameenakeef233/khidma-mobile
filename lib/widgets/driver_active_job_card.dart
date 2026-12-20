import 'package:flutter/material.dart';

import '../models/transport_booking.dart';
import '../pages/booking_detail_page.dart';
import 'trip_ui.dart';

class DriverTripJobCard extends StatelessWidget {
  const DriverTripJobCard({super.key, required this.booking});
  final TransportBooking booking;
  @override
  Widget build(BuildContext context) => TripCardShell(
    title: booking.progressTitle,
    color: statusColorOf(booking.status),
    fare: booking.fare,
    status: booking.status,
    pickup: booking.pickupName,
    destination: booking.destinationName,
    personId: booking.riderId,
    personSubtitle: 'Passenger',
    serviceIcon: Icons.directions_car_outlined,
    serviceLabel: 'Solo transportation',
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            BookingDetailPage(bookingId: booking.id, isDriver: true),
      ),
    ),
  );
}
