import 'package:flutter/material.dart';

import '../models/carpool_booking.dart';
import '../models/carpool_ride.dart';
import '../models/delivery_request.dart';
import '../pages/carpool_ride_detail_page.dart';
import '../pages/delivery_detail_page.dart';
import '../pages/delivery_finding_runner_page.dart';
import '../services/carpool_service.dart';
import '../services/delivery_service.dart';
import 'khidma_design.dart';
import 'trip_ui.dart';

const activeDeliveryStatuses = {
  'finding_driver',
  'accepted',
  'purchased',
  'awaiting_approval',
  'in_progress',
  'pending_payment',
};

bool isActiveCarpoolBooking(
  CarpoolBooking booking,
  CarpoolRide? ride, {
  DateTime? now,
}) =>
    booking.status == 'accepted' &&
    ride != null &&
    (ride.status == 'in_progress' ||
        (ride.isPreStart && ride.departureAt.isAfter(now ?? DateTime.now())));

String deliveryCategoryLabel(String value) => switch (value) {
  'parcel' => 'Parcel',
  'food' => 'Food',
  'essentials' => 'Essentials',
  _ => 'Other',
};

String deliveryProgressTitle(String status) => switch (status) {
  'finding_driver' => 'Finding a runner...',
  'accepted' => 'Runner assigned',
  'purchased' => 'Items purchased',
  'awaiting_approval' => 'Awaiting your approval',
  'pending_payment' => 'Awaiting payment',
  'in_progress' => 'Delivery in progress',
  _ => 'Delivery',
};

class ActiveDeliverySection extends StatefulWidget {
  const ActiveDeliverySection({super.key, this.requests});

  final Stream<List<DeliveryRequest>>? requests;

  @override
  State<ActiveDeliverySection> createState() => _ActiveDeliverySectionState();
}

class _ActiveDeliverySectionState extends State<ActiveDeliverySection> {
  late Stream<List<DeliveryRequest>> _requests;

  @override
  void initState() {
    super.initState();
    _requests = widget.requests ?? DeliveryService().watchMyRequestsAsRider();
  }

  void _retry() => setState(() {
    _requests = widget.requests ?? DeliveryService().watchMyRequestsAsRider();
  });

  @override
  Widget build(BuildContext context) => StreamBuilder<List<DeliveryRequest>>(
    stream: _requests,
    builder: (context, snapshot) {
      if (snapshot.hasError ||
          snapshot.connectionState == ConnectionState.done) {
        return TextButton(
          onPressed: _retry,
          child: const Text('Unable to load active deliveries. Retry'),
        );
      }
      if (!snapshot.hasData) return const SizedBox.shrink();
      final active = snapshot.data!
          .where((r) => activeDeliveryStatuses.contains(r.status))
          .toList();
      if (active.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Active delivery',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: KhidmaColors.ink,
              ),
            ),
            const SizedBox(height: 10),
            for (final request in active)
              ActiveDeliveryCard(key: ValueKey(request.id), request: request),
          ],
        ),
      );
    },
  );
}

class ActiveDeliveryCard extends StatelessWidget {
  const ActiveDeliveryCard({super.key, required this.request});
  final DeliveryRequest request;

  @override
  Widget build(BuildContext context) {
    void open() => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => request.status == 'finding_driver'
            ? DeliveryFindingRunnerPage(requestId: request.id)
            : DeliveryDetailPage(requestId: request.id),
      ),
    );
    return TripCardShell(
      title: deliveryProgressTitle(request.status),
      color: statusColorOf(request.status),
      fare: request.fare,
      status: request.status,
      pickup: request.pickupName,
      destination: request.destinationName,
      personId: request.driverId,
      personSubtitle: 'Your runner',
      serviceIcon: Icons.delivery_dining_outlined,
      serviceLabel: '${deliveryCategoryLabel(request.category)} delivery',
      progressLabels: const ['Requested', 'Runner found', 'Delivering', 'Done'],
      extra: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          StatusChip(request.status),
          StatusChip(request.paymentStatus),
        ],
      ),
      onTap: open,
      actions: OutlinedButton.icon(
        onPressed: open,
        icon: const Icon(Icons.route_outlined),
        label: const Text('View / Track'),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
      ),
    );
  }
}

class ActiveCarpoolSection extends StatefulWidget {
  const ActiveCarpoolSection({super.key, this.bookings, this.rideStream});

  final Stream<List<CarpoolBooking>>? bookings;
  final Stream<CarpoolRide?> Function(String rideId)? rideStream;

  @override
  State<ActiveCarpoolSection> createState() => _ActiveCarpoolSectionState();
}

class _ActiveCarpoolSectionState extends State<ActiveCarpoolSection> {
  final _service = CarpoolService();
  final Map<String, Stream<CarpoolRide?>> _rides = {};
  late Stream<List<CarpoolBooking>> _bookings;

  @override
  void initState() {
    super.initState();
    _bookings = widget.bookings ?? _service.watchMyBookingsAsRider();
  }

  void _retry() => setState(() {
    _bookings = widget.bookings ?? _service.watchMyBookingsAsRider();
    _rides.clear();
  });

  @override
  Widget build(BuildContext context) => StreamBuilder<List<CarpoolBooking>>(
    stream: _bookings,
    builder: (context, snapshot) {
      if (snapshot.hasError ||
          snapshot.connectionState == ConnectionState.done) {
        return TextButton(
          onPressed: _retry,
          child: const Text('Unable to load active carpool rides. Retry'),
        );
      }
      if (!snapshot.hasData) return const SizedBox.shrink();
      final accepted = snapshot.data!
          .where((b) => b.status == 'accepted')
          .toList();
      if (accepted.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final booking in accepted)
            StreamBuilder<CarpoolRide?>(
              key: ValueKey(booking.id),
              stream: _rides.putIfAbsent(
                booking.rideId,
                () =>
                    widget.rideStream?.call(booking.rideId) ??
                    _service.watchRide(booking.rideId),
              ),
              builder: (context, rideSnapshot) {
                if (rideSnapshot.hasError) {
                  return TextButton(
                    onPressed: () => setState(() {
                      _rides.remove(booking.rideId);
                    }),
                    child: const Text('Unable to load carpool ride. Retry'),
                  );
                }
                final ride = rideSnapshot.data;
                if (!isActiveCarpoolBooking(booking, ride))
                  return const SizedBox.shrink();
                return ActiveCarpoolBookingCard(booking: booking, ride: ride!);
              },
            ),
        ],
      );
    },
  );
}

class ActiveCarpoolBookingCard extends StatelessWidget {
  const ActiveCarpoolBookingCard({
    super.key,
    required this.booking,
    required this.ride,
  });
  final CarpoolBooking booking;
  final CarpoolRide ride;

  @override
  Widget build(BuildContext context) {
    void open() => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CarpoolRideDetailPage(rideId: ride.id)),
    );
    final status = ride.status == 'in_progress'
        ? 'in_progress'
        : booking.status;
    return TripCardShell(
      title: ride.status == 'in_progress'
          ? 'Carpool in progress'
          : 'Carpool booked',
      color: statusColorOf(status),
      fare: ride.pricePerSeat * booking.seatsRequested,
      status: status,
      pickup: ride.pickupName,
      destination: ride.destinationName,
      personId: ride.driverId,
      personSubtitle: 'Your driver',
      serviceIcon: Icons.groups_outlined,
      serviceLabel: 'Carpool transportation',
      progressLabels: const ['Booked', 'Seat confirmed', 'On trip', 'Done'],
      extra: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          StatusChip(booking.status),
          StatusChip(ride.status),
          StatusChip(booking.paymentStatus),
          Text(
            'Departure: ${fmtDateTime(ride.departureAt)}',
            style: TextStyle(color: KhidmaColors.mutedInk),
          ),
        ],
      ),
      onTap: open,
      actions: OutlinedButton.icon(
        onPressed: open,
        icon: const Icon(Icons.route_outlined),
        label: const Text('View Booking'),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
      ),
    );
  }
}
