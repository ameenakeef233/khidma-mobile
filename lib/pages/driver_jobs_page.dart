import 'package:flutter/material.dart';

import '../models/carpool_ride.dart';
import '../models/delivery_request.dart';
import '../models/transport_booking.dart';
import '../services/booking_service.dart';
import '../services/carpool_service.dart';
import '../services/delivery_service.dart';
import '../widgets/app_overlay.dart';
import '../widgets/khidma_design.dart';
import 'booking_detail_page.dart';
import 'carpool_slot_passengers_page.dart';
import 'delivery_detail_page.dart';
import 'my_activity_page.dart' show MarketplaceOrdersList;

String _fmtDate(DateTime dt) {
  const months = [
    'Jan', 'Feb', 'Mac', 'Apr', 'Mei', 'Jun',
    'Jul', 'Ogo', 'Sep', 'Okt', 'Nov', 'Dis',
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

class DriverJobsPage extends StatefulWidget {
  const DriverJobsPage({super.key});

  @override
  State<DriverJobsPage> createState() => _DriverJobsPageState();
}

class _DriverJobsPageState extends State<DriverJobsPage> {
  final _bookingService = BookingService();
  final _carpoolService = CarpoolService();
  final _deliveryService = DeliveryService();
  final Set<String> _busyIds = {};

  Future<void> _acceptTransport(String bookingId) async {
    setState(() => _busyIds.add(bookingId));
    try {
      await _bookingService.acceptBooking(bookingId);
      if (mounted) {
        await AppOverlay.success(
          'Booking accepted',
          'The transport job is now in your jobs.',
        );
      }
    } on BookingException catch (error) {
      if (mounted) await AppOverlay.error('Unable to accept booking', error.message);
    } catch (error) {
      if (mounted) await AppOverlay.error('Something went wrong', error.toString());
    } finally {
      if (mounted) setState(() => _busyIds.remove(bookingId));
    }
  }

  Future<void> _acceptDelivery(String requestId) async {
    if (_busyIds.contains(requestId)) return;
    setState(() => _busyIds.add(requestId));
    try {
      await AppOverlay.run('Accepting delivery...', () => _deliveryService.acceptRequest(requestId));
      if (mounted) {
        await AppOverlay.success(
          'Delivery accepted',
          'The delivery job is now in your jobs.',
        );
      }
    } on DeliveryException catch (error) {
      if (mounted) await AppOverlay.error('Unable to accept delivery', error.message);
    } catch (error) {
      if (mounted) await AppOverlay.error('Something went wrong', error.toString());
    } finally {
      if (mounted) setState(() => _busyIds.remove(requestId));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: KhidmaColors.background,
        appBar: AppBar(
          title: const Text('Driver Hub'),
          bottom: const TabBar(
            labelPadding: EdgeInsets.zero,
            labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            unselectedLabelStyle: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            tabs: [
              Tab(text: 'Solo'),
              Tab(text: 'Carpool'),
              Tab(text: 'Delivery'),
              Tab(text: 'Marketplace'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _SoloJobsTab(
              bookingService: _bookingService,
              busyIds: _busyIds,
              onAccept: _acceptTransport,
            ),
            _CarpoolJobsTab(carpoolService: _carpoolService),
            _DeliveryJobsTab(
              deliveryService: _deliveryService,
              busyIds: _busyIds,
              onAccept: _acceptDelivery,
            ),
            const MarketplaceOrdersList(selling: true),
          ],
        ),
      ),
    );
  }
}

// ---------------- SOLO ----------------
class _SoloJobsTab extends StatelessWidget {
  const _SoloJobsTab({
    required this.bookingService,
    required this.busyIds,
    required this.onAccept,
  });
  final BookingService bookingService;
  final Set<String> busyIds;
  final ValueChanged<String> onAccept;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const _SectionLabel('Available'),
        StreamBuilder<List<TransportBooking>>(
          stream: bookingService.watchAvailableBookings(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const _Loading();
            final items = snapshot.data!;
            if (items.isEmpty) {
              return const _Empty(
                'No bookings right now.',
                icon: Icons.local_taxi_outlined,
              );
            }
            return Column(
              children: items.map((b) {
                return _JobCard(
                  pickup: b.pickupName,
                  destination: b.destinationName,
                  fare: 'RM ${b.fare.toStringAsFixed(2)}',
                  meta:
                      '${b.distanceKm.toStringAsFixed(1)} km · ${_fmtDate(b.scheduledAt)}',
                  action: _AcceptButton(
                    busy: busyIds.contains(b.id),
                    onPressed: () => onAccept(b.id),
                  ),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 16),
        const _SectionLabel('My Jobs'),
        StreamBuilder<List<TransportBooking>>(
          stream: bookingService.watchMyAcceptedJobs(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const _Loading();
            final items = snapshot.data!;
            if (items.isEmpty) {
              return const _Empty(
                'No jobs yet.',
                icon: Icons.work_outline,
              );
            }
            return Column(
              children: items.map((b) {
                return _JobCard(
                  pickup: b.pickupName,
                  destination: b.destinationName,
                  statusLabel: b.status.replaceAll('_', ' '),
                  statusColor: _statusColor(b.status),
                  fare: 'RM ${b.fare.toStringAsFixed(2)}',
                  meta:
                      '${_fmtDate(b.scheduledAt)} · ${b.paymentStatus == 'paid' ? 'Paid' : 'Unpaid'}',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          BookingDetailPage(bookingId: b.id, isDriver: true),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

// ---------------- CARPOOL ----------------
class _CarpoolJobsTab extends StatelessWidget {
  const _CarpoolJobsTab({required this.carpoolService});
  final CarpoolService carpoolService;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const _SectionLabel('My Carpool Slots'),
        StreamBuilder<List<CarpoolRide>>(
          stream: carpoolService.watchMyRidesAsDriver(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const _Loading();
            final rides = snapshot.data!;
            if (rides.isEmpty) {
              return const _Empty(
                'No carpool rides yet. Post a ride from the E-Hailing tab.',
                icon: Icons.groups_outlined,
              );
            }
            return Column(
              children: rides.map((ride) {
                final joined = ride.totalSeats - ride.seatsRemaining;
                return _JobCard(
                  pickup: ride.pickupName,
                  destination: ride.destinationName,
                  statusLabel: ride.status,
                  statusColor: _statusColor(ride.status),
                  fare: 'RM ${ride.pricePerSeat.toStringAsFixed(2)}/seat',
                  meta: _fmtDate(ride.departureAt),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          CarpoolSlotPassengersPage(rideId: ride.id),
                    ),
                  ),
                  action: _SeatMeter(joined: joined, total: ride.totalSeats),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

// ---------------- DELIVERY ----------------
class _DeliveryJobsTab extends StatefulWidget {
  const _DeliveryJobsTab({
    required this.deliveryService,
    required this.busyIds,
    required this.onAccept,
  });
  final DeliveryService deliveryService;
  final Set<String> busyIds;
  final ValueChanged<String> onAccept;

  @override
  State<_DeliveryJobsTab> createState() => _DeliveryJobsTabState();
}

class _DeliveryJobsTabState extends State<_DeliveryJobsTab> {
  late Stream<List<DeliveryRequest>> _available = widget.deliveryService.watchAvailableRequests();
  late Stream<List<DeliveryRequest>> _accepted = widget.deliveryService.watchMyAcceptedRequests();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const _SectionLabel('Available'),
        StreamBuilder<List<DeliveryRequest>>(
          stream: _available,
          builder: (context, snapshot) {
            if (snapshot.hasError || snapshot.connectionState == ConnectionState.done) {
              return TextButton(onPressed: () => setState(() => _available = widget.deliveryService.watchAvailableRequests()), child: const Text('Unable to load jobs. Retry'));
            }
            if (!snapshot.hasData) return const _Loading();
            final items = snapshot.data!;
            if (items.isEmpty) {
              return const _Empty(
                'No requests right now.',
                icon: Icons.delivery_dining_outlined,
              );
            }
            return Column(
              children: items.map((d) {
                return _JobCard(
                  pickup: d.pickupName,
                  destination: d.destinationName,
                  fare: 'RM ${d.fare.toStringAsFixed(2)}',
                  meta: d.instructions,
                  metaLines: 2,
                  action: _AcceptButton(
                    busy: widget.busyIds.contains(d.id),
                    onPressed: () => widget.onAccept(d.id),
                  ),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 16),
        const _SectionLabel('My Jobs'),
        StreamBuilder<List<DeliveryRequest>>(
          stream: _accepted,
          builder: (context, snapshot) {
            if (snapshot.hasError || snapshot.connectionState == ConnectionState.done) {
              return TextButton(onPressed: () => setState(() => _accepted = widget.deliveryService.watchMyAcceptedRequests()), child: const Text('Unable to load jobs. Retry'));
            }
            if (!snapshot.hasData) return const _Loading();
            final items = snapshot.data!;
            if (items.isEmpty) {
              return const _Empty(
                'No jobs yet.',
                icon: Icons.work_outline,
              );
            }
            return Column(
              children: items.map((d) {
                return _JobCard(
                  pickup: d.pickupName,
                  destination: d.destinationName,
                  statusLabel: d.status.replaceAll('_', ' '),
                  statusColor: _statusColor(d.status),
                  fare: 'RM ${d.fare.toStringAsFixed(2)}',
                  meta: d.paymentStatus == 'paid' ? 'Paid' : 'Unpaid',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DeliveryDetailPage(requestId: d.id),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

// ---------------- SHARED WIDGETS ----------------
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
          color: KhidmaColors.ink,
        ),
      ),
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.pickup,
    required this.destination,
    this.fare,
    this.meta,
    this.metaLines = 1,
    this.statusLabel,
    this.statusColor,
    this.onTap,
    this.action,
  });

  final String pickup;
  final String destination;
  final String? fare;
  final String? meta;
  final int metaLines;
  final String? statusLabel;
  final Color? statusColor;
  final VoidCallback? onTap;
  final Widget? action;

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
              // Atas: status + fare
              if (statusLabel != null || fare != null)
                Row(
                  children: [
                    if (statusLabel != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: (statusColor ?? Colors.orange).withValues(
                            alpha: 0.15,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statusLabel!,
                          style: TextStyle(
                            color: statusColor ?? Colors.orange,
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    const Spacer(),
                    if (fare != null)
                      Text(
                        fare!,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          color: KhidmaColors.ink,
                        ),
                      ),
                  ],
                ),
              if (statusLabel != null || fare != null)
                const SizedBox(height: 12),

              // Route: pickup -> destination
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
                          pickup,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textStyle,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          destination,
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
                  maxLines: metaLines,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: KhidmaColors.mutedInk, fontSize: 12),
                ),
              ],

              if (action != null) ...[
                const SizedBox(height: 12),
                SizedBox(width: double.infinity, child: action),
              ],
            ],
          ),
        ),
      ),
    );
  }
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
        backgroundColor: KhidmaColors.primary,
        minimumSize: const Size.fromHeight(46),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
      ),
    );
  }
}

class _SeatMeter extends StatelessWidget {
  const _SeatMeter({required this.joined, required this.total});

  final int joined;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Icon(
              Icons.event_seat_outlined,
              size: 18,
              color: KhidmaColors.primary,
            ),
            const SizedBox(width: 6),
            Text(
              '$joined/$total seat diisi',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: KhidmaColors.primary,
              ),
            ),
            const Spacer(),
            Icon(Icons.chevron_right, color: KhidmaColors.mutedInk),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : joined / total,
            minHeight: 6,
            backgroundColor: const Color(0xFFE6EAE7),
          ),
        ),
      ],
    );
  }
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