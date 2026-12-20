import 'page_refresh.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../models/carpool_booking.dart';
import '../models/carpool_ride.dart';
import '../models/delivery_request.dart';
import '../models/transport_booking.dart';
import '../services/booking_service.dart';
import '../services/carpool_service.dart';
import '../services/delivery_service.dart';
import 'active_service_cards.dart';
import 'active_trip_card.dart';
import 'driver_active_job_card.dart';
import 'driver_delivery_carpool_cards.dart';
import 'driver_location_broadcaster.dart';
import 'khidma_design.dart';

List<TransportBooking> activeCustomerSolo(
  List<TransportBooking> rows,
  String userId,
) => rows
    .where(
      (r) => r.riderId == userId && activeTransportStatuses.contains(r.status),
    )
    .toList();

List<DeliveryRequest> activeCustomerDeliveries(
  List<DeliveryRequest> rows,
  String userId,
) => rows
    .where(
      (r) => r.riderId == userId && activeDeliveryStatuses.contains(r.status),
    )
    .toList();

List<CarpoolBooking> activeCustomerCarpool(
  List<CarpoolBooking> rows,
  String userId,
) => rows.where((r) => r.riderId == userId && r.status == 'accepted').toList();

List<TransportBooking> activeDriverSolo(
  List<TransportBooking> rows,
  String userId,
) => rows
    .where(
      (r) =>
          r.driverId == userId &&
          {'accepted', 'in_progress'}.contains(r.status),
    )
    .toList();

List<DeliveryRequest> activeDriverDeliveries(
  List<DeliveryRequest> rows,
  String userId,
) => rows
    .where(
      (r) =>
          r.driverId == userId &&
          {
            'accepted',
            'purchased',
            'awaiting_approval',
            'in_progress',
          }.contains(r.status),
    )
    .toList();

List<CarpoolRide> activeDriverCarpool(
  List<CarpoolRide> rows,
  String userId,
  DateTime now,
) => rows.where((r) => r.driverId == userId && r.isManageable(now)).toList();

class HomeDashboardStreams {
  const HomeDashboardStreams({
    required this.customerSolo,
    required this.customerDelivery,
    required this.customerCarpool,
    required this.driverSolo,
    required this.driverDelivery,
    required this.driverCarpool,
    required this.ride,
  });

  final Stream<List<TransportBooking>> customerSolo;
  final Stream<List<DeliveryRequest>> customerDelivery;
  final Stream<List<CarpoolBooking>> customerCarpool;
  final Stream<List<TransportBooking>> driverSolo;
  final Stream<List<DeliveryRequest>> driverDelivery;
  final Stream<List<CarpoolRide>> driverCarpool;
  final Stream<CarpoolRide?> Function(String id) ride;

  factory HomeDashboardStreams.live() {
    final solo = BookingService();
    final delivery = DeliveryService();
    final carpool = CarpoolService();
    return HomeDashboardStreams(
      customerSolo: solo.watchMyBookingsAsRider(),
      customerDelivery: delivery.watchMyRequestsAsRider(),
      customerCarpool: carpool.watchMyBookingsAsRider(),
      driverSolo: solo.watchMyAcceptedJobs(),
      driverDelivery: delivery.watchMyAcceptedRequests(),
      driverCarpool: carpool.watchMyRidesAsDriver(),
      ride: carpool.watchRide,
    );
  }
}

class HomeActiveDashboard extends StatefulWidget {
  const HomeActiveDashboard({
    super.key,
    required this.userId,
    required this.isDriver,
    this.showCustomer = true,
    this.streams,
    this.onActiveTransportChanged,
  });
  final String userId;
  final bool isDriver;
  final bool showCustomer;
  final HomeDashboardStreams? streams;
  final ValueChanged<bool>? onActiveTransportChanged;

  @override
  State<HomeActiveDashboard> createState() => _HomeActiveDashboardState();
}

class _HomeActiveDashboardState extends State<HomeActiveDashboard> {
  late HomeDashboardStreams _streams;
  final Map<String, CarpoolRide?> _rideValues = {};
  bool? _reportedActiveTransport;
  Timer? _timeTick;
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    _streams = widget.streams ?? HomeDashboardStreams.live();
    _timeTick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timeTick?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }

  void _retry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    setState(() {
      _rideValues.clear();
      _streams = widget.streams ?? HomeDashboardStreams.live();
    });
  }

  void _retryAfterError() {
    _retryTimer ??= Timer(const Duration(seconds: 10), () {
      if (mounted) _retry();
    });
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w800,
        color: context.khidma.ink,
      ),
    ),
  );

  Widget _feedback(String message, {bool error = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: error
        ? TextButton(onPressed: _retry, child: Text('$message Retry'))
        : Text(message, style: TextStyle(color: context.khidma.mutedInk)),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (widget.showCustomer) _customer(),
      if (widget.isDriver) _driver(),
    ],
  );

  Widget _customer() => RefreshStreamBuilder<List<TransportBooking>>(
    streamKey: _streams,
    createStream: () =>
        (widget.streams ?? HomeDashboardStreams.live()).customerSolo,
    builder: (context, soloSnap) => RefreshStreamBuilder<List<DeliveryRequest>>(
      streamKey: _streams,
      createStream: () =>
          (widget.streams ?? HomeDashboardStreams.live()).customerDelivery,
      builder: (context, deliverySnap) =>
          RefreshStreamBuilder<List<CarpoolBooking>>(
            streamKey: _streams,
            createStream: () =>
                (widget.streams ?? HomeDashboardStreams.live()).customerCarpool,
            builder: (context, carpoolSnap) {
              final solo = activeCustomerSolo(
                soloSnap.hasError ? [] : soloSnap.data ?? [],
                widget.userId,
              );
              final deliveries = activeCustomerDeliveries(
                deliverySnap.hasError ? [] : deliverySnap.data ?? [],
                widget.userId,
              );
              final carpool = activeCustomerCarpool(
                carpoolSnap.hasError ? [] : carpoolSnap.data ?? [],
                widget.userId,
              );
              final wanted = carpool.map((b) => b.rideId).toSet();
              _rideValues.removeWhere((id, _) => !wanted.contains(id));
              final hasError =
                  soloSnap.hasError ||
                  deliverySnap.hasError ||
                  carpoolSnap.hasError;
              if (hasError) _retryAfterError();
              final loading =
                  !soloSnap.hasData ||
                  !deliverySnap.hasData ||
                  !carpoolSnap.hasData;
              final hasActiveCarpool = carpool.any(
                (booking) => isActiveCarpoolBooking(
                  booking,
                  _rideValues[booking.rideId],
                ),
              );
              final waitingForRide = carpool.any(
                (booking) => !_rideValues.containsKey(booking.rideId),
              );
              final activeTransport = solo.isNotEmpty || hasActiveCarpool;
              if ((activeTransport ||
                      (!loading && !waitingForRide && !hasError)) &&
                  _reportedActiveTransport != activeTransport) {
                _reportedActiveTransport = activeTransport;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    widget.onActiveTransportChanged?.call(activeTransport);
                  }
                });
              }
              final visible =
                  hasError ||
                  loading ||
                  waitingForRide ||
                  solo.isNotEmpty ||
                  deliveries.isNotEmpty ||
                  hasActiveCarpool;
              return Offstage(
                offstage: !visible,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (solo.isNotEmpty ||
                          deliveries.isNotEmpty ||
                          hasActiveCarpool)
                        _heading('Your Active Bookings'),
                      if (hasError)
                        _feedback('Unable to load all bookings.', error: true),
                      for (final booking in solo)
                        PassengerTripCard(
                          key: ValueKey('solo-${booking.id}'),
                          booking: booking,
                        ),
                      for (final request in deliveries)
                        ActiveDeliveryCard(
                          key: ValueKey('delivery-${request.id}'),
                          request: request,
                        ),
                      for (final booking in carpool)
                        RefreshStreamBuilder<CarpoolRide?>(
                          key: ValueKey('carpool-${booking.id}'),
                          streamKey: _streams,
                          createStream: () =>
                              (widget.streams ?? HomeDashboardStreams.live())
                                  .ride(booking.rideId),
                          builder: (context, rideSnap) {
                            if (rideSnap.hasError) {
                              _retryAfterError();
                              return _feedback(
                                'Unable to load a carpool booking.',
                                error: true,
                              );
                            }
                            final ride = rideSnap.data;
                            if ((rideSnap.hasData ||
                                    rideSnap.connectionState ==
                                        ConnectionState.done) &&
                                (!_rideValues.containsKey(booking.rideId) ||
                                    _rideValues[booking.rideId] != ride)) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted)
                                  setState(
                                    () => _rideValues[booking.rideId] = ride,
                                  );
                              });
                            }
                            if (!isActiveCarpoolBooking(booking, ride)) {
                              return const SizedBox.shrink();
                            }
                            return ActiveCarpoolBookingCard(
                              booking: booking,
                              ride: ride!,
                            );
                          },
                        ),
                      if ((loading || waitingForRide) &&
                          solo.isEmpty &&
                          deliveries.isEmpty &&
                          !hasActiveCarpool)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 16),
                          child: LinearProgressIndicator(),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
    ),
  );

  Widget _driver() => RefreshStreamBuilder<List<TransportBooking>>(
    streamKey: _streams,
    createStream: () =>
        (widget.streams ?? HomeDashboardStreams.live()).driverSolo,
    builder: (context, soloSnap) => RefreshStreamBuilder<List<DeliveryRequest>>(
      streamKey: _streams,
      createStream: () =>
          (widget.streams ?? HomeDashboardStreams.live()).driverDelivery,
      builder: (context, deliverySnap) =>
          RefreshStreamBuilder<List<CarpoolRide>>(
            streamKey: _streams,
            createStream: () =>
                (widget.streams ?? HomeDashboardStreams.live()).driverCarpool,
            builder: (context, carpoolSnap) {
              final solo = activeDriverSolo(
                soloSnap.hasError ? [] : soloSnap.data ?? [],
                widget.userId,
              );
              final deliveries = activeDriverDeliveries(
                deliverySnap.hasError ? [] : deliverySnap.data ?? [],
                widget.userId,
              );
              final carpool = activeDriverCarpool(
                carpoolSnap.hasError ? [] : carpoolSnap.data ?? [],
                widget.userId,
                DateTime.now(),
              );
              final hasError =
                  soloSnap.hasError ||
                  deliverySnap.hasError ||
                  carpoolSnap.hasError;
              if (hasError) _retryAfterError();
              final loading =
                  !soloSnap.hasData ||
                  !deliverySnap.hasData ||
                  !carpoolSnap.hasData;
              final hasJobs =
                  solo.isNotEmpty ||
                  deliveries.isNotEmpty ||
                  carpool.isNotEmpty;
              return DriverLocationBroadcaster(
                enabled: hasJobs,
                child: Offstage(
                  offstage: !hasJobs && !loading && !hasError,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (hasJobs) _heading('Your Active Jobs'),
                        if (hasError)
                          _feedback('Unable to load all jobs.', error: true),
                        for (final booking in solo)
                          DriverTripJobCard(
                            key: ValueKey('job-solo-${booking.id}'),
                            booking: booking,
                          ),
                        for (final request in deliveries)
                          DriverDeliveryJobCard(
                            key: ValueKey('job-delivery-${request.id}'),
                            request: request,
                          ),
                        for (final ride in carpool)
                          DriverCarpoolJobCard(
                            key: ValueKey('job-carpool-${ride.id}'),
                            ride: ride,
                          ),
                        if (loading &&
                            solo.isEmpty &&
                            deliveries.isEmpty &&
                            carpool.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 16),
                            child: LinearProgressIndicator(),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
    ),
  );
}
