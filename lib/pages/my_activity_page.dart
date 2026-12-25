import '../widgets/activity_details.dart';
import 'marketplace_order_detail_page.dart';
import '../widgets/attention_viewed.dart';
import '../widgets/page_refresh.dart';
import '../services/app_mode_service.dart';
import '../widgets/service_state.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../models/carpool_booking.dart';
import '../models/carpool_ride.dart';
import '../models/delivery_request.dart';
import '../models/marketplace_listing.dart';
import '../models/transport_booking.dart';
import '../services/booking_service.dart';
import '../services/carpool_service.dart';
import '../services/delivery_service.dart';
import '../services/marketplace_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/marketplace_ui.dart';
import '../services/campus_service.dart';
import '../widgets/campus_ui.dart';
import '../widgets/rated_profile_name.dart';
import '../widgets/attention_badge.dart';
import '../services/pending_payment_service.dart';
import '../widgets/trip_ui.dart' show fmtDateTime;
import 'booking_detail_page.dart';
import 'carpool_ride_detail_page.dart';
import 'delivery_detail_page.dart';
import 'finding_driver_page.dart';

const _pastStatuses = {'completed', 'cancelled', 'rejected', 'expired'};
bool _isPast(String status) => _pastStatuses.contains(status);

String _fmt(DateTime dt) {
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
  final p = l.hour >= 12 ? 'PM' : 'AM';
  final m = l.minute.toString().padLeft(2, '0');
  return '${l.day} ${months[l.month - 1]} · $h:$m $p';
}

Color _statusColor(String status) {
  switch (status) {
    case 'open':
    case 'accepted':
    case 'in_progress':
    case 'completed':
    case 'paid':
      return Colors.green;
    case 'full':
      return const Color(0xFF2F6BFF);
    case 'cancelled':
    case 'rejected':
    case 'expired':
      return Colors.red;
    default:
      return Colors.orange;
  }
}

class MyActivityPage extends StatelessWidget {
  const MyActivityPage({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    if (AppModeService.currentMode == AppMode.driver) {
      return const MarketplacePurchasesPage();
    }
    return PendingPaymentsBuilder(
      builder: (context, pending) => DefaultTabController(
        length: 4,
        initialIndex: initialTab,
        child: Scaffold(
          backgroundColor: context.khidma.background,
          appBar: AppBar(
            title: const Text('My Activity'),
            bottom: TabBar(
              labelPadding: EdgeInsets.zero,
              labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              unselectedLabelStyle: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              tabs: [
                Tab(
                  child: AttentionBadge(
                    count: pending.rides,
                    child: const Text('Rides'),
                  ),
                ),
                Tab(
                  child: AttentionBadge(
                    count: pending.carpool,
                    child: const Text('Carpool'),
                  ),
                ),
                Tab(
                  child: AttentionBadge(
                    count: pending.delivery,
                    child: const Text('Delivery'),
                  ),
                ),
                Tab(
                  child: AttentionBadge(
                    count: pending.market,
                    child: const Text('Market'),
                  ),
                ),
              ],
            ),
          ),
          body: PageRefresh(
            child: TabBarView(
              children: [
                _RidesTab(),
                CarpoolActivityTab(),
                _DeliveryTab(),
                const _MarketTab(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Purchase history is shared by Normal and Driver personalities.
class MarketplacePurchasesPage extends StatelessWidget {
  const MarketplacePurchasesPage({super.key, this.service});
  final MarketplaceService? service;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.khidma.background,
    appBar: AppBar(centerTitle: true, title: const Text('My Purchases')),
    body: PageRefresh(
      child: MarketplaceOrdersList(
        selling: false,
        service: service,
        grid: true,
      ),
    ),
  );
}

// ---------------- RIDES ----------------
class _RidesTab extends StatelessWidget {
  final _service = BookingService();

  @override
  Widget build(BuildContext context) {
    return RecoverableStreamBuilder<List<TransportBooking>>(
      createStream: () => _service.watchMyBookingsAsRider(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const _Loading();
        return _SplitList<TransportBooking>(
          items: snapshot.data!,
          needsAttention: (b) => hasPendingPayment(b.status, b.paymentStatus),
          isPast: (b) => _isPast(b.status),
          emptyText: 'No rides yet.',
          emptyIcon: Icons.local_taxi_outlined,
          builder: (b) => _ActivityCard(
            paymentPending: hasPendingPayment(b.status, b.paymentStatus),
            pickup: b.pickupName,
            destination: b.destinationName,
            statusLabel: activityStatusLabel(b.status),
            statusColor: _statusColor(b.status),
            price: 'RM ${b.fare.toStringAsFixed(2)}',
            meta:
                '${b.distanceKm.toStringAsFixed(1)} km · ${_fmt(b.scheduledAt)} · ${b.paymentStatus == 'paid' ? 'Paid' : 'Unpaid'}',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => b.status == 'finding_driver'
                    ? FindingDriverPage(bookingId: b.id)
                    : BookingDetailPage(bookingId: b.id, isDriver: false),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---------------- CARPOOL ----------------
String carpoolActivityStatus(
  CarpoolBooking booking,
  CarpoolRide? ride,
  DateTime now,
) {
  if (booking.status != 'accepted' || ride == null) return booking.status;
  if (ride.status == 'completed' ||
      ride.status == 'cancelled' ||
      ride.status == 'expired') {
    return ride.status;
  }
  return ride.status == 'in_progress' ? 'in_progress' : booking.status;
}

class CarpoolActivityTab extends StatefulWidget {
  CarpoolActivityTab({super.key, CarpoolService? service})
    : _service = service ?? CarpoolService();
  final CarpoolService _service;

  @override
  State<CarpoolActivityTab> createState() => _CarpoolActivityTabState();
}

class _CarpoolActivityTabState extends State<CarpoolActivityTab> {
  late final Stream<List<CarpoolBooking>> _bookings = widget._service
      .watchMyBookingsAsRider();
  late final Stream<List<CarpoolRide>> _owned = widget._service
      .watchMyRidesAsDriver();
  final Map<String, CarpoolRide?> _rideValues = {};
  final Map<String, StreamSubscription<CarpoolRide?>> _rideSubscriptions = {};
  Timer? _expiryTick;

  @override
  void initState() {
    super.initState();
    _expiryTick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _watchPassengerRides(List<CarpoolBooking> bookings) {
    final ids = bookings.map((b) => b.rideId).toSet();
    for (final id in _rideSubscriptions.keys.toList()) {
      if (!ids.contains(id)) {
        _rideSubscriptions.remove(id)?.cancel();
        _rideValues.remove(id);
      }
    }
    for (final id in ids) {
      _rideSubscriptions.putIfAbsent(
        id,
        () => widget._service
            .watchRide(id)
            .listen(
              (ride) {
                if (mounted) setState(() => _rideValues[id] = ride);
              },
              onError: (Object _, StackTrace __) {
                if (mounted) setState(() => _rideValues[id] = null);
              },
            ),
      );
    }
  }

  @override
  void dispose() {
    _expiryTick?.cancel();
    for (final subscription in _rideSubscriptions.values) {
      subscription.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RecoverableStreamBuilder<List<CarpoolBooking>>(
      createStream: () => _bookings,
      builder: (context, bookingsSnapshot) =>
          RecoverableStreamBuilder<List<CarpoolRide>>(
            createStream: () => _owned,
            builder: (context, ridesSnapshot) {
              if (!bookingsSnapshot.hasData || !ridesSnapshot.hasData)
                return const _Loading();
              _watchPassengerRides(bookingsSnapshot.data!);
              final entries = <Object>[
                ...ridesSnapshot.data!,
                ...bookingsSnapshot.data!,
              ];
              return _SplitList<Object>(
                items: entries,
                needsAttention: (entry) =>
                    entry is CarpoolBooking &&
                    hasPendingPayment(
                      carpoolActivityStatus(
                        entry,
                        _rideValues[entry.rideId],
                        DateTime.now(),
                      ),
                      entry.paymentStatus,
                    ),
                isPast: (entry) => entry is CarpoolRide
                    ? !entry.isManageable(DateTime.now())
                    : _isPast(
                        carpoolActivityStatus(
                          entry as CarpoolBooking,
                          _rideValues[entry.rideId],
                          DateTime.now(),
                        ),
                      ),
                emptyText: 'No carpool journeys yet.',
                ongoingEmptyText: 'No ongoing journeys.',
                emptyIcon: Icons.groups_outlined,
                builder: (entry) {
                  if (entry is CarpoolRide) {
                    final status = entry.status;
                    return _ActivityCard(
                      pickup: entry.pickupName,
                      destination: entry.destinationName,
                      statusLabel:
                          'Driver ride · ${activityStatusLabel(status)}',
                      statusColor: _statusColor(status),
                      price: 'RM ${entry.pricePerSeat.toStringAsFixed(2)}',
                      meta:
                          '${fmtDateTime(entry.departureAt)} · ${entry.totalSeats - entry.seatsRemaining}/${entry.totalSeats} seats',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              CarpoolRideDetailPage(rideId: entry.id),
                        ),
                      ),
                    );
                  }
                  final booking = entry as CarpoolBooking;
                  final ride = _rideValues[booking.rideId];
                  final status = carpoolActivityStatus(
                    booking,
                    ride,
                    DateTime.now(),
                  );
                  return _ActivityCard(
                    paymentPending: hasPendingPayment(
                      status,
                      booking.paymentStatus,
                    ),
                    pickup: ride?.pickupName ?? '...',
                    destination: ride?.destinationName ?? '...',
                    statusLabel: 'Passenger · ${activityStatusLabel(status)}',
                    statusColor: _statusColor(status),
                    price: ride == null
                        ? null
                        : 'RM ${ride.pricePerSeat.toStringAsFixed(2)}',
                    meta: ride == null
                        ? null
                        : '${fmtDateTime(ride.departureAt)} · ${booking.seatsRequested} seat · ${booking.paymentStatus == 'paid' ? 'Paid' : 'Unpaid'}',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            CarpoolRideDetailPage(rideId: booking.rideId),
                      ),
                    ),
                  );
                },
              );
            },
          ),
    );
  }
}

// ---------------- DELIVERY ----------------
class _DeliveryTab extends StatelessWidget {
  final _service = DeliveryService();

  @override
  Widget build(BuildContext context) {
    return RecoverableStreamBuilder<List<DeliveryRequest>>(
      createStream: () => _service.watchMyRequestsAsRider(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const _Loading();
        return _SplitList<DeliveryRequest>(
          items: snapshot.data!,
          needsAttention: (d) => hasPendingPayment(d.status, d.paymentStatus),
          isPast: (d) => _isPast(d.status),
          emptyText: 'No deliveries yet.',
          emptyIcon: Icons.delivery_dining_outlined,
          builder: (d) => _ActivityCard(
            paymentPending: hasPendingPayment(d.status, d.paymentStatus),
            pickup: d.pickupName,
            destination: d.destinationName,
            statusLabel: activityStatusLabel(d.status),
            statusColor: _statusColor(d.status),
            price: 'RM ${d.fare.toStringAsFixed(2)}',
            meta:
                '${d.paymentStatus == 'paid' ? 'Paid' : 'Unpaid'} · ${d.runnerSummary}',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => DeliveryDetailPage(requestId: d.id),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---------------- MARKETPLACE ----------------
class _MarketTab extends StatelessWidget {
  const _MarketTab();
  @override
  Widget build(BuildContext context) =>
      const MarketplaceOrdersList(selling: false, grid: true);
}

/// Dikongsi dengan Driver Hub (selling = true).
class MarketplaceOrdersList extends StatefulWidget {
  const MarketplaceOrdersList({
    super.key,
    required this.selling,
    this.service,
    this.showIntro = false,
    this.grid = false,
  });

  final bool selling;
  final MarketplaceService? service;
  final bool showIntro;
  final bool grid;

  @override
  State<MarketplaceOrdersList> createState() => _MarketplaceOrdersListState();
}

class _MarketplaceOrdersListState extends State<MarketplaceOrdersList> {
  String filter = 'all';
  late final service = widget.service ?? MarketplaceService();
  int generation = 0;
  Stream<List<Map<String, dynamic>>> _load() => widget.selling
      ? service.watchMySalesRaw()
      : service.watchMyPurchasesRaw();
  @override
  void didUpdateWidget(covariant MarketplaceOrdersList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selling != widget.selling) {
      generation++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final selling = widget.selling;
    return PageRefresh(
      child: RefreshStreamBuilder<List<Map<String, dynamic>>>(
        key: ValueKey(generation),
        createStream: _load,
        builder: (context, snapshot) {
          if (snapshot.hasError ||
              (snapshot.connectionState == ConnectionState.done &&
                  !snapshot.hasData)) {
            return RefreshContent(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Unable to load orders.'),
                    TextButton(
                      onPressed: () => setState(() {
                        generation++;
                      }),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snapshot.hasData) return const _Loading();
          final all = snapshot.data!
              .where(
                (row) => {'paid', 'refunded'}.contains(row['payment_status']),
              )
              .toList();
          final rows = all.where((row) {
            final past = _isPast(row['status'] as String? ?? 'pending');
            return filter == 'all' || (filter == 'past' ? past : !past);
          }).toList();
          if (widget.grid) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(20, selling ? 0 : 20, 20, 32),
              children: [
                MarketTabs<String>(
                  selected: filter,
                  onChanged: (value) => setState(() => filter = value),
                  segments: const [
                    ButtonSegment(value: 'all', label: Text('All')),
                    ButtonSegment(value: 'ongoing', label: Text('Ongoing')),
                    ButtonSegment(value: 'past', label: Text('Past')),
                  ],
                ),
                const SizedBox(height: KhidmaLayout.itemGap),
                if (rows.isEmpty)
                  ServiceState(
                    icon: Icons.shopping_bag_outlined,
                    title: filter != 'all'
                        ? 'No ${filter == 'past' ? 'past' : 'ongoing'} orders'
                        : selling
                        ? 'No incoming orders yet'
                        : 'No purchases yet',
                    message: filter != 'all'
                        ? 'Choose All to see your other orders.'
                        : selling
                        ? 'New orders will appear here.'
                        : 'Your purchases will appear here after you buy an item.',
                  )
                else
                  MarketGrid(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    extraHeight: 56,
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      return AttentionViewed(
                        kind: selling ? '' : 'receipt',
                        id: row['id'] as String,
                        child: _OrderCard(
                          key: ValueKey(row['id']),
                          row: row,
                          selling: selling,
                          service: service,
                          grid: true,
                        ),
                      );
                    },
                  ),
              ],
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              if (rows.isEmpty)
                CampusPanel(
                  child: CampusEmpty(
                    Icons.shopping_bag_outlined,
                    selling ? 'No incoming orders yet' : 'No purchases yet',
                    selling ? 'New orders and enquiries will appear here.' : 'Your purchases will be kept here when you find something you love.',
                  ),
                ),
              for (final r in rows)
                AttentionViewed(
                  kind: selling ? '' : 'receipt',
                  id: r['id'] as String,
                  child: _OrderCard(
                    key: ValueKey(r['id']),
                    row: r,
                    selling: selling,
                    service: service,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _OrderCard extends StatefulWidget {
  const _OrderCard({
    super.key,
    required this.row,
    required this.selling,
    required this.service,
    this.grid = false,
  });
  final MarketplaceService service;
  final bool grid;

  final Map<String, dynamic> row;
  final bool selling;

  @override
  State<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<_OrderCard> {
  @override
  Widget build(BuildContext context) {
    final amount =
        ((widget.row['amount'] as num?)?.toDouble() ?? 0) +
        ((widget.row['shipping_fee'] as num?)?.toDouble() ?? 0);
    final payment = widget.row['payment_status'] as String? ?? 'unpaid';
    final deal = widget.row['deal_method'] as String?;
    final created = DateTime.tryParse(
      widget.row['created_at'] as String? ?? '',
    );
    return RefreshStreamBuilder<MarketplaceListing?>(
      createStream: () => widget.service
          .getListing(widget.row['listing_id'] as String)
          .asStream(),
      builder: (context, snapshot) {
        final listing = snapshot.data;
        final metaParts = <String>[
          if (deal != null)
            switch (deal) {
              'delivery' =>
                widget.row['shipping_fee'] != null &&
                        widget.row['fulfillment_method'] == null
                    ? 'Seller arranging delivery'
                    : widget.row['fulfillment_method'] == 'seller'
                    ? 'Seller arranges delivery'
                    : 'KHIDMA Delivery',
              'cod' => 'Seller arranges delivery',
              _ => 'Meetup',
            },
          if (created != null) _fmt(created),
        ];
        final pending =
            deal != null &&
            hasPendingPayment(
              widget.row['status'] as String? ?? 'pending',
              payment,
            );
        final status = widget.row['status'] as String? ?? 'pending';
        void open() => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) =>
                MarketplaceOrderDetailPage(orderId: widget.row['id'] as String),
          ),
        );
        if (widget.grid) {
          return Material(
            color: context.khidma.card,
            borderRadius: KhidmaLayout.cardRadius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: open,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: MarketImage(url: listing?.imageUrl)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          listing?.name ??
                              (snapshot.connectionState ==
                                      ConnectionState.waiting
                                  ? 'Loading…'
                                  : 'Listing unavailable'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'RM ${amount.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: context.khidma.accent,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            if (pending) ...[
                              const PaymentDueIndicator(),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                activityStatusLabel(
                                  status,
                                  marketplace: true,
                                  dealMethod: deal,
                                  paymentStatus: payment,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: context.khidma.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          metaParts.join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: context.khidma.mutedInk,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: open,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            alignment: Alignment.centerLeft,
                          ),
                          child: const Text('View order'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Material(
            color: context.khidma.card,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: open,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MarketImage(url: listing?.imageUrl, size: 58),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            listing?.name ??
                                (snapshot.connectionState ==
                                        ConnectionState.waiting
                                    ? 'Loading…'
                                    : 'Listing unavailable'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                            ),
                          ),
                        ),
                        if (pending)
                          const Padding(
                            padding: EdgeInsets.only(left: 8),
                            child: PaymentDueIndicator(),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          'RM ${amount.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: context.khidma.accent,
                          ),
                        ),
                        MarketTag(
                          activityStatusLabel(
                            status,
                            marketplace: true,
                            dealMethod: deal,
                            paymentStatus: payment,
                          ),
                          active: payment == 'paid' && status != 'cancelled',
                        ),
                      ],
                    ),
                    if (CampusService.enabled &&
                        (widget.selling
                                ? widget.row['buyer_id']
                                : widget.row['seller_id'])
                            is String)
                      RatedProfileName(
                        userId:
                            (widget.selling
                                    ? widget.row['buyer_id']
                                    : widget.row['seller_id'])
                                as String,
                        role: widget.selling ? 'buyer' : 'seller',
                        compact: true,
                      ),
                    const SizedBox(height: 10),
                    Text(
                      metaParts.join(' · '),
                      style: campusCaption.copyWith(fontSize: 12),
                    ),
                    if (deal == 'meetup')
                      Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Meetup · Pay directly to the seller',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.khidma.mutedInk,
                          ),
                        ),
                      ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: open,
                      icon: Icon(
                        !widget.selling &&
                                widget.row['delivery_request_id'] != null
                            ? Icons.local_shipping_outlined
                            : Icons.chat_bubble_outline,
                      ),
                      label: Text(
                        !widget.selling &&
                                widget.row['delivery_request_id'] != null
                            ? 'View delivery'
                            : 'Open order chat',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---------------- SHARED WIDGETS ----------------
class _SplitList<T> extends StatelessWidget {
  const _SplitList({
    required this.items,
    required this.isPast,
    required this.builder,
    required this.emptyText,
    required this.emptyIcon,
    this.ongoingEmptyText = 'No activity in progress.',
    this.needsAttention,
  });

  final List<T> items;
  final bool Function(T) isPast;
  final Widget Function(T) builder;
  final String emptyText;
  final IconData emptyIcon;
  final String ongoingEmptyText;
  final bool Function(T)? needsAttention;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [_Empty(emptyText, icon: emptyIcon)],
      );
    }
    final attention = items
        .where((i) => needsAttention?.call(i) == true)
        .toList();
    final rest = items.where((i) => needsAttention?.call(i) != true);
    final ongoing = rest.where((i) => !isPast(i)).toList();
    final past = rest.where(isPast).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        if (attention.isNotEmpty) ...[
          _SectionLabel('Payment needed', count: attention.length),
          ...attention.map(builder),
          const SizedBox(height: 16),
        ],
        _SectionLabel('Ongoing', count: ongoing.length),
        if (ongoing.isEmpty)
          _Empty(ongoingEmptyText, icon: Icons.hourglass_empty)
        else
          ...ongoing.map(builder),
        if (past.isNotEmpty) ...[
          const SizedBox(height: 16),
          _SectionLabel('Past', count: past.length),
          ...past.map(builder),
        ],
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.count});
  final String text;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Row(
        children: [
          Text(
            text,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: context.khidma.ink,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: context.khidma.softGreen,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: context.khidma.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    this.pickup,
    this.destination,
    this.title,
    this.titleIcon,
    this.price,
    this.meta,
    this.statusLabel,
    this.statusColor,
    this.paymentPending = false,
    this.notice,
    this.onTap,
  });

  /// Untuk kad route (rides, carpool, delivery)
  final String? pickup;
  final String? destination;

  /// Untuk kad biasa (marketplace)
  final String? title;
  final IconData? titleIcon;

  final String? price;
  final String? meta;
  final String? statusLabel;
  final Color? statusColor;
  final bool paymentPending;
  final Widget? notice;
  final VoidCallback? onTap;

  Widget _dot(Color c) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      border: Border.all(color: c, width: 2.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF2F6BFF);
    const green = Color(0xFF2FB36D);
    final textStyle = TextStyle(
      fontSize: 14,
      height: 1.3,
      fontWeight: FontWeight.w600,
      color: context.khidma.ink,
    );
    final color = statusColor ?? Colors.orange;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: context.khidma.card,
        borderRadius: KhidmaLayout.cardRadius,
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: InkWell(
        borderRadius: KhidmaLayout.cardRadius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Atas: status + harga
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (statusLabel != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        statusLabel!,
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  if (paymentPending) const PaymentDueIndicator(),
                  if (price != null)
                    Text(
                      price!,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: context.khidma.ink,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              if (title != null)
                Row(
                  children: [
                    if (titleIcon != null) ...[
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: context.khidma.softGreen,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          titleIcon,
                          size: 18,
                          color: context.khidma.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        title!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textStyle,
                      ),
                    ),
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        const SizedBox(height: 4),
                        _dot(blue),
                        Container(
                          width: 2,
                          height: 22,
                          color: const Color(0xFFD9DDDA),
                        ),
                        _dot(green),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pickup ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textStyle,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            destination ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textStyle,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

              if (meta != null && meta!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  meta!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.khidma.mutedInk,
                    fontSize: 12,
                  ),
                ),
              ],
              if (notice != null) ...[const SizedBox(height: 10), notice!],
            ],
          ),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) =>
      const RefreshContent(child: Center(child: CircularProgressIndicator()));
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
      margin: const EdgeInsets.only(bottom: 12),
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
