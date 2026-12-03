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
import '../widgets/meetup_payment_notice.dart';
import '../widgets/trip_ui.dart' show fmtDateTime;
import 'booking_detail_page.dart';
import 'carpool_ride_detail_page.dart';
import 'delivery_detail_page.dart';
import 'finding_driver_page.dart';
import 'marketplace_chat_page.dart';

const _pastStatuses = {'completed', 'cancelled', 'rejected', 'expired'};
bool _isPast(String status) => _pastStatuses.contains(status);

String _fmt(DateTime dt) {
  const months = [
    'Jan',
    'Feb',
    'Mac',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Ogo',
    'Sep',
    'Okt',
    'Nov',
    'Dis',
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
  const MyActivityPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: KhidmaColors.background,
        appBar: AppBar(
          title: const Text('My Activity'),
          bottom: const TabBar(
            labelPadding: EdgeInsets.zero,
            labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            unselectedLabelStyle: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            tabs: [
              Tab(text: 'Rides'),
              Tab(text: 'Carpool'),
              Tab(text: 'Delivery'),
              Tab(text: 'Market'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _RidesTab(),
            CarpoolActivityTab(),
            _DeliveryTab(),
            const _MarketTab(),
          ],
        ),
      ),
    );
  }
}

// ---------------- RIDES ----------------
class _RidesTab extends StatelessWidget {
  final _service = BookingService();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TransportBooking>>(
      stream: _service.watchMyBookingsAsRider(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const _Loading();
        return _SplitList<TransportBooking>(
          items: snapshot.data!,
          isPast: (b) => _isPast(b.status),
          emptyText: 'Tiada booking lagi.',
          emptyIcon: Icons.local_taxi_outlined,
          builder: (b) => _ActivityCard(
            pickup: b.pickupName,
            destination: b.destinationName,
            statusLabel: b.status.replaceAll('_', ' '),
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
  if (ride.isPreStart && !ride.departureAt.isAfter(now)) return 'expired';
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
    return StreamBuilder<List<CarpoolBooking>>(
      stream: _bookings,
      builder: (context, bookingsSnapshot) => StreamBuilder<List<CarpoolRide>>(
        stream: _owned,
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
                final status =
                    !entry.isManageable(DateTime.now()) &&
                        (entry.status == 'open' || entry.status == 'full')
                    ? 'expired'
                    : entry.status;
                return _ActivityCard(
                  pickup: entry.pickupName,
                  destination: entry.destinationName,
                  statusLabel: 'Driver ride · ${status.replaceAll('_', ' ')}',
                  statusColor: _statusColor(status),
                  price: 'RM ${entry.pricePerSeat.toStringAsFixed(2)}',
                  meta:
                      '${fmtDateTime(entry.departureAt)} · ${entry.totalSeats - entry.seatsRemaining}/${entry.totalSeats} seats',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CarpoolRideDetailPage(rideId: entry.id),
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
                pickup: ride?.pickupName ?? '...',
                destination: ride?.destinationName ?? '...',
                statusLabel: 'Passenger · ${status.replaceAll('_', ' ')}',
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
    return StreamBuilder<List<DeliveryRequest>>(
      stream: _service.watchMyRequestsAsRider(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const _Loading();
        return _SplitList<DeliveryRequest>(
          items: snapshot.data!,
          isPast: (d) => _isPast(d.status),
          emptyText: 'Tiada delivery lagi.',
          emptyIcon: Icons.delivery_dining_outlined,
          builder: (d) => _ActivityCard(
            pickup: d.pickupName,
            destination: d.destinationName,
            statusLabel: d.status.replaceAll('_', ' '),
            statusColor: _statusColor(d.status),
            price: 'RM ${d.fare.toStringAsFixed(2)}',
            meta:
                '${d.paymentStatus == 'paid' ? 'Paid' : 'Unpaid'} · ${d.instructions}',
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
class _MarketTab extends StatefulWidget {
  const _MarketTab();

  @override
  State<_MarketTab> createState() => _MarketTabState();
}

class _MarketTabState extends State<_MarketTab> {
  bool _selling = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Buying')),
                ButtonSegment(value: true, label: Text('Selling')),
              ],
              selected: {_selling},
              onSelectionChanged: (s) => setState(() => _selling = s.first),
            ),
          ),
        ),
        Expanded(child: MarketplaceOrdersList(selling: _selling)),
      ],
    );
  }
}

/// Dikongsi dengan Driver Hub (selling = true).
class MarketplaceOrdersList extends StatefulWidget {
  const MarketplaceOrdersList({super.key, required this.selling});

  final bool selling;

  @override
  State<MarketplaceOrdersList> createState() => _MarketplaceOrdersListState();
}

class _MarketplaceOrdersListState extends State<MarketplaceOrdersList> {
  final service = MarketplaceService();
  int generation = 0;
  late Stream<List<Map<String, dynamic>>> orders = _load();
  Stream<List<Map<String, dynamic>>> _load() => widget.selling
      ? service.watchMySalesRaw()
      : service.watchMyPurchasesRaw();
  @override
  void didUpdateWidget(covariant MarketplaceOrdersList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selling != widget.selling) {
      generation++;
      orders = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final selling = widget.selling;
    return StreamBuilder<List<Map<String, dynamic>>>(
      key: ValueKey(generation),
      stream: orders,
      builder: (context, snapshot) {
        if (snapshot.hasError ||
            snapshot.connectionState == ConnectionState.done) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Unable to load orders.'),
                TextButton(
                  onPressed: () => setState(() {
                    generation++;
                    orders = _load();
                  }),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        if (!snapshot.hasData) return const _Loading();
        final rows = snapshot.data!;
        if (rows.isEmpty) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              _Empty(
                selling ? 'No incoming orders yet.' : 'No purchases yet.',
                icon: Icons.storefront_outlined,
              ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: rows
              .map(
                (r) => _OrderCard(
                  key: ValueKey(r['id']),
                  row: r,
                  selling: selling,
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _OrderCard extends StatefulWidget {
  const _OrderCard({super.key, required this.row, required this.selling});

  final Map<String, dynamic> row;
  final bool selling;

  @override
  State<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<_OrderCard> {
  late final Future<MarketplaceListing?> _future = MarketplaceService()
      .getListing(widget.row['listing_id'] as String);

  @override
  Widget build(BuildContext context) {
    final amount = (widget.row['amount'] as num?)?.toDouble() ?? 0;
    final payment = widget.row['payment_status'] as String? ?? 'unpaid';
    final deal = widget.row['deal_method'] as String?;
    final created = DateTime.tryParse(
      widget.row['created_at'] as String? ?? '',
    );
    return FutureBuilder<MarketplaceListing?>(
      future: _future,
      builder: (context, snapshot) {
        final listing = snapshot.data;
        final metaParts = <String>[
          if (deal != null) deal,
          if (created != null) _fmt(created),
        ];
        return _ActivityCard(
          title:
              listing?.name ??
              (snapshot.connectionState == ConnectionState.waiting
                  ? 'Loading...'
                  : 'Listing unavailable'),
          titleIcon: Icons.storefront_outlined,
          statusLabel: payment == 'paid' ? 'paid' : 'unpaid',
          statusColor: _statusColor(payment),
          price: 'RM ${amount.toStringAsFixed(2)}',
          meta: metaParts.join(' · '),
          notice: deal == 'meetup' ? const MeetupPaymentNotice() : null,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  !widget.selling && widget.row['delivery_request_id'] != null
                  ? DeliveryDetailPage(
                      requestId: widget.row['delivery_request_id'] as String,
                    )
                  : MarketplaceChatPage(
                      orderId: widget.row['id'] as String,
                      otherPartyName: widget.selling ? 'Buyer' : 'Seller',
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
    this.ongoingEmptyText = 'Tiada yang sedang berjalan.',
  });

  final List<T> items;
  final bool Function(T) isPast;
  final Widget Function(T) builder;
  final String emptyText;
  final IconData emptyIcon;
  final String ongoingEmptyText;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [_Empty(emptyText, icon: emptyIcon)],
      );
    }
    final ongoing = items.where((i) => !isPast(i)).toList();
    final past = items.where(isPast).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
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
              color: KhidmaColors.ink,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: KhidmaColors.softGreen,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: KhidmaColors.primary,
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
    const textStyle = TextStyle(
      fontSize: 14,
      height: 1.3,
      fontWeight: FontWeight.w600,
      color: KhidmaColors.ink,
    );
    final color = statusColor ?? Colors.orange;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: KhidmaColors.card,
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
                  if (price != null)
                    Text(
                      price!,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: KhidmaColors.ink,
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
                        decoration: const BoxDecoration(
                          color: KhidmaColors.softGreen,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          titleIcon,
                          size: 18,
                          color: KhidmaColors.primary,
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
                  style: TextStyle(color: KhidmaColors.mutedInk, fontSize: 12),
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
      const Center(child: CircularProgressIndicator());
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
        color: KhidmaColors.card,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Row(
        children: [
          Icon(icon, color: KhidmaColors.mutedInk),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: KhidmaColors.mutedInk, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
