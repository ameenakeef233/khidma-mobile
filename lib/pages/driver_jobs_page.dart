import '../widgets/page_refresh.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/transaction_review.dart';
import '../models/shared_resource.dart';
import 'campus_resource_page.dart';

import '../models/carpool_ride.dart';
import '../models/delivery_request.dart';
import '../models/transport_booking.dart';
import '../services/app_mode_service.dart';
import '../services/booking_service.dart';
import '../services/carpool_service.dart';
import '../services/delivery_service.dart';
import '../services/driver_status_service.dart';
import '../services/driver_vehicle_service.dart';
import '../widgets/app_mode_host.dart';
import '../widgets/app_overlay.dart';
import '../widgets/driver_work_panel.dart';
import '../widgets/driver_location_broadcaster.dart';
import '../widgets/khidma_design.dart';
import '../widgets/attention_badge.dart';
import '../widgets/driver_active_job_card.dart';
import '../widgets/driver_delivery_carpool_cards.dart';
import '../services/pending_payment_service.dart';
import '../widgets/service_state.dart';
import 'booking_detail_page.dart';
import 'carpool_ride_detail_page.dart';
import 'delivery_detail_page.dart';
import 'register_driver_page.dart';
import 'post_carpool_ride_page.dart';

enum DriverJobStage { available, active, history }

bool driverJobMatchesStage(String status, DriverJobStage stage) =>
    switch (stage) {
      DriverJobStage.available => status == 'finding_driver',
      DriverJobStage.active => const {
        'accepted',
        'in_progress',
        'purchased',
        'awaiting_approval',
      }.contains(status),
      DriverJobStage.history => const {
        'completed',
        'cancelled',
        'rejected',
        'expired',
      }.contains(status),
    };

bool driverCarpoolMatchesStage(
  CarpoolRide ride,
  DriverJobStage stage,
  DateTime now,
) => switch (stage) {
  DriverJobStage.available => false,
  DriverJobStage.active => ride.isManageable(now),
  DriverJobStage.history => ride.isFinished,
};

String _fmtDate(DateTime dt) {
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
  final l = dt.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  return '${l.day} ${months[l.month - 1]} · $h:${l.minute.toString().padLeft(2, '0')} ${l.hour >= 12 ? 'PM' : 'AM'}';
}

Color _statusColor(String status) => switch (status) {
  'cancelled' || 'rejected' || 'expired' => Colors.red.shade700,
  'completed' || 'paid' => KhidmaColors.primary,
  _ => KhidmaColors.accent,
};

class DriverJobsPage extends StatefulWidget {
  const DriverJobsPage({
    super.key,
    this.asWorkHome = false,
    this.onOpenProfile,
    this.modeService,
    this.bookingService,
    this.carpoolService,
    this.deliveryService,
    this.driverStatusService,
    this.vehicleService,
    this.trackLocation = true,
  });
  final bool asWorkHome;
  final bool trackLocation;
  final VoidCallback? onOpenProfile;
  final AppModeService? modeService;
  final BookingService? bookingService;
  final CarpoolService? carpoolService;
  final DeliveryService? deliveryService;
  final DriverStatusService? driverStatusService;
  final DriverVehicleService? vehicleService;

  @override
  State<DriverJobsPage> createState() => _DriverJobsPageState();
}

class _DriverJobsPageState extends State<DriverJobsPage> {
  late final _bookingService = widget.bookingService ?? BookingService();
  late final _carpoolService = widget.carpoolService ?? CarpoolService();
  late final _deliveryService = widget.deliveryService ?? DeliveryService();
  late final _locationSolo = _bookingService.watchMyAcceptedJobs();
  late final _locationDelivery = _deliveryService.watchMyAcceptedRequests();
  late final _locationCarpool = _carpoolService.watchMyRidesAsDriver();
  final _scrollController = ScrollController();
  int _serviceIndex = -1;
  DriverJobStage _stage = DriverJobStage.available;
  final Set<String> _busyIds = {};

  Future<void> _accept(
    String id,
    Future<void> Function(String vehicleId) action,
  ) async {
    if (_busyIds.contains(id)) return;
    setState(() => _busyIds.add(id));
    try {
      final vehicleId = await activeVehicleForJob(
        context,
        vehicleService: widget.vehicleService,
      );
      if (vehicleId == null || !mounted) return;
      await action(vehicleId);
      if (mounted) {
        setState(() => _stage = DriverJobStage.active);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scrollController.hasClients) {
            _scrollController.animateTo(
              0,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Job accepted. Find it in Active.')),
        );
      }
    } on BookingException catch (e) {
      if (mounted) AppOverlay.error('Unable to accept job', e.message);
    } on DeliveryException catch (e) {
      if (mounted) AppOverlay.error('Unable to accept job', e.message);
    } catch (_) {
      if (mounted) {
        AppOverlay.error(
          'Unable to accept job',
          'Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final driver =
        widget.modeService?.isDriverMode ??
        (AppModeService.currentMode == AppMode.driver);
    if (!driver) return const ModeRestrictedPage(requiredMode: AppMode.driver);
    return _WorkLocationHost(
      enabled: widget.trackLocation,
      userId: _bookingService.currentUserId,
      solo: _locationSolo,
      delivery: _locationDelivery,
      carpool: _locationCarpool,
      service: widget.driverStatusService,
      child: Scaffold(
        backgroundColor: context.khidma.background,
        appBar: AppBar(
          automaticallyImplyLeading: !widget.asWorkHome,
          centerTitle: true,
          title: Text(widget.asWorkHome ? 'Jobs' : 'Driver Hub'),
          actions: const [],
        ),
        body: PageRefresh(
          child: ListView(
            key: const ValueKey('work-scroll'),
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              DriverAvailabilityCard(
                service: widget.driverStatusService,
                modeService: widget.modeService,
                vehicleService: widget.vehicleService,
              ),
              const SizedBox(height: 20),
              _JobStages(
                value: _stage,
                onChanged: (value) => setState(() => _stage = value),
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (index, name) in [
                      'All',
                      'Private Ride',
                      'Carpool',
                      'Delivery',
                    ].indexed)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(name),
                          selected: _serviceIndex == index - 1,
                          showCheckmark: false,
                          selectedColor: context.khidma.softGreen,
                          backgroundColor: context.khidma.card,
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            color: _serviceIndex == index - 1
                                ? context.khidma.primary
                                : context.khidma.mutedInk,
                            fontWeight: FontWeight.w600,
                          ),
                          onSelected: (_) =>
                              setState(() => _serviceIndex = index - 1),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              switch (_serviceIndex) {
                -1 => _AllJobsTab(
                  key: ValueKey('all-$_stage'),
                  stage: _stage,
                  bookingService: _bookingService,
                  deliveryService: _deliveryService,
                  carpoolService: _carpoolService,
                  busyIds: _busyIds,
                  onAcceptSolo: (id) => _accept(
                    id,
                    (vehicle) =>
                        _bookingService.acceptBooking(id, vehicleId: vehicle),
                  ),
                  onAcceptDelivery: (id) => _accept(
                    id,
                    (vehicle) =>
                        _deliveryService.acceptRequest(id, vehicleId: vehicle),
                  ),
                ),
                0 => _SoloJobsTab(
                  key: ValueKey('solo-$_stage'),
                  stage: _stage,
                  bookingService: _bookingService,
                  busyIds: _busyIds,
                  onAccept: (id) => _accept(
                    id,
                    (vehicle) =>
                        _bookingService.acceptBooking(id, vehicleId: vehicle),
                  ),
                ),
                1 => _CarpoolJobsTab(
                  key: ValueKey('carpool-$_stage'),
                  stage: _stage,
                  carpoolService: _carpoolService,
                ),
                _ => _DeliveryJobsTab(
                  key: ValueKey('delivery-$_stage'),
                  stage: _stage,
                  deliveryService: _deliveryService,
                  busyIds: _busyIds,
                  onAccept: (id) => _accept(
                    id,
                    (vehicle) =>
                        _deliveryService.acceptRequest(id, vehicleId: vehicle),
                  ),
                ),
              },
            ],
          ),
        ),
      ),
    );
  }
}

/// Keep existing job tracking alive while any shared bottom tab is open.
class _WorkLocationHost extends StatelessWidget {
  const _WorkLocationHost({
    required this.enabled,
    required this.userId,
    required this.solo,
    required this.delivery,
    required this.carpool,
    required this.child,
    this.service,
  });
  final String? userId;
  final bool enabled;
  final Stream<List<TransportBooking>> solo;
  final Stream<List<DeliveryRequest>> delivery;
  final Stream<List<CarpoolRide>> carpool;
  final Widget child;
  final DriverStatusService? service;
  @override
  Widget build(BuildContext context) => StreamBuilder<List<TransportBooking>>(
    stream: solo,
    builder: (context, s) => StreamBuilder<List<DeliveryRequest>>(
      stream: delivery,
      builder: (context, d) => StreamBuilder<List<CarpoolRide>>(
        stream: carpool,
        builder: (context, c) {
          final active =
              (s.data ?? []).any(
                (j) =>
                    j.driverId == userId &&
                    driverJobMatchesStage(j.status, DriverJobStage.active),
              ) ||
              (d.data ?? []).any(
                (j) =>
                    j.driverId == userId &&
                    driverJobMatchesStage(j.status, DriverJobStage.active),
              ) ||
              (c.data ?? []).any(
                (r) => r.driverId == userId && r.isManageable(DateTime.now()),
              );
          return DriverLocationBroadcaster(
            enabled: enabled && active,
            service: service,
            child: child,
          );
        },
      ),
    ),
  );
}

DateTime driverJobCreatedAt(Object job) => switch (job) {
  TransportBooking b => b.createdAt ?? b.scheduledAt,
  DeliveryRequest d => d.createdAt,
  CarpoolRide r => r.createdAt,
  _ => throw ArgumentError('Unsupported driver job'),
};

String _driverJobKey(Object job) => switch (job) {
  TransportBooking b => 'transport:${b.id}',
  DeliveryRequest d => 'delivery:${d.id}',
  CarpoolRide r => 'carpool:${r.id}',
  _ => throw ArgumentError('Unsupported driver job'),
};

List<Object> newestDriverJobs(Iterable<Object> jobs) =>
    jobs.toList()..sort((a, b) {
      final time = driverJobCreatedAt(b).compareTo(driverJobCreatedAt(a));
      return time == 0 ? _driverJobKey(a).compareTo(_driverJobKey(b)) : time;
    });

class _AllJobsTab extends StatefulWidget {
  const _AllJobsTab({
    super.key,
    required this.stage,
    required this.bookingService,
    required this.deliveryService,
    required this.carpoolService,
    required this.busyIds,
    required this.onAcceptSolo,
    required this.onAcceptDelivery,
  });
  final DriverJobStage stage;
  final BookingService bookingService;
  final DeliveryService deliveryService;
  final CarpoolService carpoolService;
  final Set<String> busyIds;
  final ValueChanged<String> onAcceptSolo, onAcceptDelivery;
  @override
  State<_AllJobsTab> createState() => _AllJobsTabState();
}

class _AllJobsTabState extends State<_AllJobsTab> {
  int soloGeneration = 0, deliveryGeneration = 0, carpoolGeneration = 0;
  @override
  Widget build(
    BuildContext context,
  ) => RefreshStreamBuilder<List<TransportBooking>>(
    streamKey: soloGeneration,
    createStream: widget.stage == DriverJobStage.available
        ? widget.bookingService.watchAvailableBookings
        : widget.bookingService.watchMyAcceptedJobs,
    builder: (context, soloSnapshot) =>
        RefreshStreamBuilder<List<DeliveryRequest>>(
          streamKey: deliveryGeneration,
          createStream: widget.stage == DriverJobStage.available
              ? widget.deliveryService.watchAvailableRequests
              : widget.deliveryService.watchMyAcceptedRequests,
          builder: (context, deliverySnapshot) =>
              RefreshStreamBuilder<List<CarpoolRide>>(
                streamKey: carpoolGeneration,
                createStream: widget.stage == DriverJobStage.available
                    ? () => Stream.value([])
                    : widget.carpoolService.watchMyRidesAsDriver,
                builder: (context, carpoolSnapshot) {
                  final solo = _SoloJobsTab(
                    stage: widget.stage,
                    bookingService: widget.bookingService,
                    busyIds: widget.busyIds,
                    onAccept: widget.onAcceptSolo,
                  );
                  final delivery = _DeliveryJobsTab(
                    stage: widget.stage,
                    deliveryService: widget.deliveryService,
                    busyIds: widget.busyIds,
                    onAccept: widget.onAcceptDelivery,
                  );
                  final carpool = _CarpoolJobsTab(
                    stage: widget.stage,
                    carpoolService: widget.carpoolService,
                  );
                  final jobs = newestDriverJobs([
                    if (!soloSnapshot.hasError)
                      ...(soloSnapshot.data ?? []).where(solo.matches),
                    if (!deliverySnapshot.hasError)
                      ...(deliverySnapshot.data ?? []).where(delivery.matches),
                    if (!carpoolSnapshot.hasError)
                      ...(carpoolSnapshot.data ?? []).where(carpool.matches),
                  ]);
                  final waiting = [
                    soloSnapshot.connectionState,
                    deliverySnapshot.connectionState,
                    carpoolSnapshot.connectionState,
                  ].contains(ConnectionState.waiting);
                  final errors = <(String, VoidCallback)>[
                    if (soloSnapshot.hasError)
                      ('private rides', () => setState(() => soloGeneration++)),
                    if (deliverySnapshot.hasError)
                      (
                        'deliveries',
                        () => setState(() => deliveryGeneration++),
                      ),
                    if (carpoolSnapshot.hasError)
                      (
                        'carpool rides',
                        () => setState(() => carpoolGeneration++),
                      ),
                  ];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (jobs.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'Newest first',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.khidma.mutedInk,
                            ),
                          ),
                        ),
                      for (final (service, retry) in errors)
                        TextButton.icon(
                          onPressed: retry,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text('Couldn’t load $service. Retry'),
                        ),
                      if (waiting)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 16),
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                      if (jobs.isEmpty && !waiting && errors.isEmpty)
                        _Empty(switch (widget.stage) {
                          DriverJobStage.available =>
                            'No job requests available right now.',
                          DriverJobStage.active => 'No active jobs.',
                          DriverJobStage.history => 'No past jobs yet.',
                        }, icon: Icons.work_outline),
                      for (final job in jobs)
                        KeyedSubtree(
                          key: ValueKey('all-job-${_driverJobKey(job)}'),
                          child: switch (job) {
                            TransportBooking b => solo.buildCard(context, b),
                            DeliveryRequest d => delivery.buildCard(context, d),
                            CarpoolRide r => carpool.buildCard(context, r),
                            _ => const SizedBox.shrink(),
                          },
                        ),
                      if (widget.stage == DriverJobStage.available) ...[
                        const SizedBox(height: 20),
                        carpool,
                      ],
                    ],
                  );
                },
              ),
        ),
  );
}

class _SoloJobsTab extends StatelessWidget {
  const _SoloJobsTab({
    super.key,
    required this.stage,
    required this.bookingService,
    required this.busyIds,
    required this.onAccept,
  });
  final DriverJobStage stage;
  final BookingService bookingService;
  final Set<String> busyIds;
  final ValueChanged<String> onAccept;
  @override
  Widget build(BuildContext context) => _JobResults<TransportBooking>(
    createStream: stage == DriverJobStage.available
        ? bookingService.watchAvailableBookings
        : bookingService.watchMyAcceptedJobs,
    emptyMessage: stage == DriverJobStage.available
        ? 'No private ride jobs available right now.'
        : stage == DriverJobStage.active
        ? 'No active private ride jobs.'
        : 'No past private ride jobs yet.',
    filter: matches,
    card: buildCard,
  );

  bool matches(TransportBooking b) =>
      driverJobMatchesStage(b.status, stage) &&
      (stage == DriverJobStage.available
          ? b.riderId != bookingService.currentUserId && b.driverId == null
          : b.driverId == bookingService.currentUserId);

  Widget buildCard(BuildContext context, TransportBooking b) =>
      stage == DriverJobStage.active
      ? DriverTripJobCard(booking: b)
      : _JobCard(
          serviceLabel: 'Private ride',
          reputation: b.riderReputation,
          personId: b.riderId,
          serviceIcon: Icons.directions_car_outlined,
          pickup: b.pickupName,
          destination: b.destinationName,
          paymentPending: hasPendingPayment(b.status, b.paymentStatus),
          fare: 'RM ${b.fare.toStringAsFixed(2)}',
          meta:
              '${_fmtDate(b.scheduledAt)} · ${b.distanceKm.toStringAsFixed(1)} km · ${b.paymentStatus == 'paid' ? 'Paid' : 'Unpaid'}',
          statusLabel: stage == DriverJobStage.available
              ? null
              : b.status.replaceAll('_', ' '),
          statusColor: _statusColor(b.status),
          action: stage == DriverJobStage.available
              ? _AcceptButton(
                  busy: busyIds.contains(b.id),
                  onPressed: () => onAccept(b.id),
                )
              : null,
          onTap: stage == DriverJobStage.available
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        BookingDetailPage(bookingId: b.id, isDriver: true),
                  ),
                ),
        );
}

class _CarpoolJobsTab extends StatelessWidget {
  const _CarpoolJobsTab({
    super.key,
    required this.stage,
    required this.carpoolService,
  });
  final DriverJobStage stage;
  final CarpoolService carpoolService;
  @override
  Widget build(BuildContext context) {
    if (stage == DriverJobStage.available) {
      return Material(
        color: context.khidma.card,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.khidma.softGreen,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(
                    Icons.groups_outlined,
                    size: 26,
                    color: context.khidma.accent,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Offer a carpool ride',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Choose your route, departure time and seats.',
                style: TextStyle(
                  fontSize: 12,
                  color: context.khidma.mutedInk,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const PostCarpoolRidePage(),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Post a carpool ride'),
              ),
            ],
          ),
        ),
      );
    }
    return _JobResults<CarpoolRide>(
      createStream: carpoolService.watchMyRidesAsDriver,
      emptyMessage: stage == DriverJobStage.active
          ? 'No active carpool rides. Post a ride from Available.'
          : 'No past carpool rides yet.',
      filter: matches,
      card: buildCard,
    );
  }

  bool matches(CarpoolRide r) =>
      r.driverId == carpoolService.currentUserId &&
      driverCarpoolMatchesStage(r, stage, DateTime.now());

  Widget buildCard(BuildContext context, CarpoolRide r) =>
      stage == DriverJobStage.active
      ? DriverCarpoolJobCard(ride: r)
      : _JobCard(
          serviceLabel: 'Carpool',
          serviceIcon: Icons.groups_outlined,
          pickup: r.pickupName,
          destination: r.destinationName,
          fare: 'RM ${r.pricePerSeat.toStringAsFixed(2)}/seat',
          meta: _fmtDate(r.departureAt),
          statusLabel: r.status.replaceAll('_', ' '),
          statusColor: _statusColor(r.status),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CarpoolRideDetailPage(rideId: r.id),
            ),
          ),
          action: _SeatMeter(
            joined: r.totalSeats - r.seatsRemaining,
            total: r.totalSeats,
          ),
        );
}

class _DeliveryJobsTab extends StatelessWidget {
  const _DeliveryJobsTab({
    super.key,
    required this.stage,
    required this.deliveryService,
    required this.busyIds,
    required this.onAccept,
  });
  final DriverJobStage stage;
  final DeliveryService deliveryService;
  final Set<String> busyIds;
  final ValueChanged<String> onAccept;
  @override
  Widget build(BuildContext context) => _JobResults<DeliveryRequest>(
    createStream: stage == DriverJobStage.available
        ? deliveryService.watchAvailableRequests
        : deliveryService.watchMyAcceptedRequests,
    emptyMessage: stage == DriverJobStage.available
        ? 'No delivery jobs available right now.'
        : stage == DriverJobStage.active
        ? 'No active delivery jobs.'
        : 'No past delivery jobs yet.',
    filter: matches,
    card: buildCard,
  );

  bool matches(DeliveryRequest d) =>
      driverJobMatchesStage(d.status, stage) &&
      (stage == DriverJobStage.available
          ? d.riderId != deliveryService.currentUserId && d.driverId == null
          : d.driverId == deliveryService.currentUserId);

  Widget buildCard(BuildContext context, DeliveryRequest d) =>
      stage == DriverJobStage.active
      ? DriverDeliveryJobCard(request: d)
      : _JobCard(
          serviceLabel:
              '${d.category[0].toUpperCase()}${d.category.substring(1)} delivery',
          serviceIcon: Icons.delivery_dining_outlined,
          reputation: d.riderReputation,
          personId: d.riderId,
          pickup: d.pickupName,
          destination: d.destinationName,
          paymentPending: hasPendingPayment(d.status, d.paymentStatus),
          fare: 'RM ${d.fare.toStringAsFixed(2)}',
          meta: stage == DriverJobStage.available
              ? d.runnerSummary
              : '${_fmtDate(d.createdAt)} · ${d.paymentStatus == 'paid' ? 'Paid' : 'Unpaid'}',
          metaLines: 2,
          statusLabel: stage == DriverJobStage.available
              ? null
              : d.status.replaceAll('_', ' '),
          statusColor: _statusColor(d.status),
          action: stage == DriverJobStage.available
              ? _AcceptButton(
                  busy: busyIds.contains(d.id),
                  onPressed: () => onAccept(d.id),
                )
              : null,
          onTap: stage == DriverJobStage.available
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DeliveryDetailPage(requestId: d.id),
                  ),
                ),
        );
}

class _JobResults<T> extends StatelessWidget {
  const _JobResults({
    required this.createStream,
    required this.emptyMessage,
    required this.filter,
    required this.card,
  });
  final Stream<List<T>> Function() createStream;
  final String emptyMessage;
  final bool Function(T) filter;
  final Widget Function(BuildContext, T) card;
  @override
  Widget build(BuildContext context) => RecoverableStreamBuilder<List<T>>(
    createStream: createStream,
    builder: (context, snapshot) {
      if (!snapshot.hasData) return const _Loading();
      final items = snapshot.data!.where(filter).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (items.isEmpty)
            _Empty(emptyMessage, icon: Icons.work_outline)
          else
            for (final item in items) card(context, item),
        ],
      );
    },
  );
}

// ---------------- SHARED WIDGETS ----------------
class _JobCard extends StatelessWidget {
  const _JobCard({
    this.reputation,
    this.personId,
    required this.pickup,
    required this.destination,
    required this.serviceLabel,
    required this.serviceIcon,
    this.fare,
    this.meta,
    this.metaLines = 1,
    this.statusLabel,
    this.statusColor,
    this.paymentPending = false,
    this.onTap,
    this.action,
  });
  final String pickup, destination, serviceLabel;
  final Map<String, dynamic>? reputation;
  final String? personId;
  final IconData serviceIcon;
  final String? fare, meta, statusLabel;
  final int metaLines;
  final Color? statusColor;
  final bool paymentPending;
  final VoidCallback? onTap;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Material(
      color: context.khidma.card,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (reputation != null && personId != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    onTap: () => openCampusResource(
                      context,
                      SharedResource('profile', personId!),
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          reputation!['name'] ?? 'Campus member',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        ReputationLabel(reputation: reputation),
                      ],
                    ),
                  ),
                ),
              LayoutBuilder(
                builder: (context, c) {
                  final title = Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: context.khidma.softGreen.withValues(alpha: .7),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          serviceIcon,
                          size: 18,
                          color: context.khidma.primary,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          serviceLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.khidma.mutedInk,
                          ),
                        ),
                      ),
                    ],
                  );
                  final amount = Text(
                    fare ?? '',
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.5,
                    ),
                  );
                  if (MediaQuery.textScalerOf(context).scale(19) > 27 ||
                      c.maxWidth < 260) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [title, const SizedBox(height: 12), amount],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: 12),
                      amount,
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              _JobPlace(
                name: pickup,
                icon: Icons.radio_button_checked_rounded,
                color: context.khidma.primary,
              ),
              Padding(
                padding: const EdgeInsets.only(left: 6, top: 4, bottom: 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 1,
                    height: 12,
                    color: const Color(0xFFE4D8CE),
                  ),
                ),
              ),
              _JobPlace(
                name: destination,
                icon: Icons.place_outlined,
                color: context.khidma.accent,
              ),
              if (meta?.isNotEmpty == true) ...[
                const SizedBox(height: 14),
                Text(
                  meta!,
                  maxLines: metaLines,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    color: context.khidma.mutedInk,
                  ),
                ),
              ],
              if (statusLabel != null || paymentPending) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (statusLabel != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: (statusColor ?? context.khidma.accent)
                              .withValues(alpha: .08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statusLabel!,
                          style: TextStyle(
                            fontSize: 10,
                            color: statusColor ?? context.khidma.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (paymentPending) const PaymentDueIndicator(),
                  ],
                ),
              ],
              if (action != null) ...[const SizedBox(height: 16), action!],
              if (onTap != null) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      'View details',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: context.khidma.accent,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: context.khidma.accent,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _JobPlace extends StatelessWidget {
  const _JobPlace({
    required this.name,
    required this.icon,
    required this.color,
  });
  final String name;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Icon(icon, size: 14, color: color),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
        ),
      ),
    ],
  );
}

class _JobStages extends StatelessWidget {
  const _JobStages({required this.value, required this.onChanged});
  final DriverJobStage value;
  final ValueChanged<DriverJobStage> onChanged;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final width = MediaQuery.textScalerOf(context).scale(13) > 18
          ? math.max(c.maxWidth, 440.0)
          : c.maxWidth;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          width: width,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: context.khidma.card,
            borderRadius: BorderRadius.circular(18),
          ),
          child: SegmentedButton<DriverJobStage>(
            expandedInsets: EdgeInsets.zero,
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              side: BorderSide.none,
              selectedBackgroundColor: context.khidma.primary,
              selectedForegroundColor: Colors.white,
              backgroundColor: context.khidma.card,
              foregroundColor: context.khidma.mutedInk,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            segments: const [
              ButtonSegment(
                value: DriverJobStage.available,
                label: Text('Available'),
              ),
              ButtonSegment(
                value: DriverJobStage.active,
                label: Text('Active'),
              ),
              ButtonSegment(
                value: DriverJobStage.history,
                label: Text('History'),
              ),
            ],
            selected: {value},
            onSelectionChanged: (selection) => onChanged(selection.single),
          ),
        ),
      );
    },
  );
}

class _AcceptButton extends StatelessWidget {
  const _AcceptButton({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: busy ? null : onPressed,
      icon: busy
          ? const SizedBox(
              height: 16,
              width: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.check_rounded, size: 20),
      label: Text(busy ? 'Accepting...' : 'Accept'),
      style: FilledButton.styleFrom(
        backgroundColor: context.khidma.actionSurface,
        minimumSize: const Size.fromHeight(46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
      ),
    );
  }
}

class _SeatMeter extends StatelessWidget {
  const _SeatMeter({required this.joined, required this.total});
  final int joined, total;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '$joined / $total seats filled',
        style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
      ),
      const SizedBox(height: 8),
      LinearProgressIndicator(
        value: total > 0 ? (joined / total).clamp(0, 1) : 0,
        color: context.khidma.accent,
        backgroundColor: context.khidma.softGreen,
        minHeight: 6,
      ),
    ],
  );
}

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 20),
    child: Center(child: CircularProgressIndicator()),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text, {this.icon = Icons.inbox_outlined});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.khidma.card,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Row(
        children: [
          Icon(icon, color: context.khidma.mutedInk),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: context.khidma.mutedInk, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
