import 'dart:async';

import 'package:flutter/material.dart';
import 'package:fyptest/widgets/app_overlay.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../models/transport_booking.dart';
import '../services/booking_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/trip_ui.dart';
import '../widgets/live_driver_distance_card.dart';
import '../widgets/sos_button.dart';
import 'booking_detail_page.dart';


const _blue = Color(0xFF2F6BFF);
const _green = Color(0xFF2FB36D);
const _fallbackCampus = LatLng(3.0738, 101.4996);

class FindingDriverPage extends StatefulWidget {
  const FindingDriverPage({super.key, required this.bookingId});

  final String bookingId;

  @override
  State<FindingDriverPage> createState() => _FindingDriverPageState();
}

class _FindingDriverPageState extends State<FindingDriverPage> {
  final _bookingService = BookingService();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEAEFF5),
      body: StreamBuilder<TransportBooking?>(
        stream: _bookingService.watchBooking(widget.bookingId),
        builder: (context, snapshot) {
          final booking = snapshot.data;
          if (booking == null) {
            return const Center(child: CircularProgressIndicator());
          }
          switch (booking.status) {
            case 'accepted':
            case 'in_progress':
              return _BookedLayout(booking: booking, found: true);
            case 'completed':
              return _CompletedView(booking: booking);
            case 'cancelled':
              return const _CancelledView();
            default:
              return _BookedLayout(booking: booking, found: false);
          }
        },
      ),
    );
  }
}

class _BookedLayout extends StatefulWidget {
  const _BookedLayout({required this.booking, required this.found});

  final TransportBooking booking;
  final bool found;

  @override
  State<_BookedLayout> createState() => _BookedLayoutState();
}

class _BookedLayoutState extends State<_BookedLayout> {
  static const _pickupId = MarkerId('pickup');
  static const _destId = MarkerId('destination');

  final _bookingService = BookingService();
  GoogleMapController? _controller;
  bool _isCancelling = false;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  LatLng get _pickupLatLng {
    final b = widget.booking;
    if (b.pickupLat == 0 && b.pickupLng == 0) return _fallbackCampus;
    return LatLng(b.pickupLat, b.pickupLng);
  }

  LatLng? get _destLatLng {
    final b = widget.booking;
    final lat = b.destinationLat;
    final lng = b.destinationLng;
    if (lat == null || lng == null || (lat == 0 && lng == 0)) return null;
    return LatLng(lat, lng);
  }

  Future<void> _focus(LatLng pos, MarkerId id) async {
    final c = _controller;
    if (c == null) return;
    try {
      await c.animateCamera(CameraUpdate.newLatLngZoom(pos, 17.5));
      await c.showMarkerInfoWindow(id);
    } catch (_) {}
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan booking?'),
        content: const Text('Kami akan berhenti cari driver untuk trip ni.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tak jadi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, batal'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _isCancelling = true);
    try {
      await AppOverlay.run(
        'Cancelling...',
        () => _bookingService.cancelBooking(widget.booking.id),
      );
      AppOverlay.success(
        'Booking cancelled',
        'We stopped looking for a driver.',
      );
    } on BookingException catch (e) {
      AppOverlay.error('Cannot cancel', e.message);
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.found ? _green : _blue;
    final pickup = _pickupLatLng;
    final dest = _destLatLng;

    return Stack(
      children: [
        Positioned.fill(
          child: GoogleMap(
            initialCameraPosition: CameraPosition(target: pickup, zoom: 17),
            padding: const EdgeInsets.only(bottom: 340),
            markers: {
              Marker(
                markerId: _pickupId,
                position: pickup,
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  widget.found
                      ? BitmapDescriptor.hueGreen
                      : BitmapDescriptor.hueAzure,
                ),
                infoWindow: InfoWindow(
                  title: 'PICKUP',
                  snippet: widget.booking.pickupName,
                ),
              ),
              if (dest != null)
                Marker(
                  markerId: _destId,
                  position: dest,
                  icon: BitmapDescriptor.defaultMarkerWithHue(
                    BitmapDescriptor.hueGreen,
                  ),
                  infoWindow: InfoWindow(
                    title: 'DROPOFF',
                    snippet: widget.booking.destinationName,
                  ),
                ),
            },
            circles: {
              Circle(
                circleId: const CircleId('pickup_radius'),
                center: pickup,
                radius: 35,
                fillColor: accent.withOpacity(0.22),
                strokeColor: accent.withOpacity(0.5),
                strokeWidth: 1,
              ),
            },
            onMapCreated: (controller) {
              _controller = controller;
              Future.delayed(const Duration(milliseconds: 500), () {
                controller.showMarkerInfoWindow(_pickupId);
              });
            },
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: false,
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(),
              elevation: 2,
              child: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  widget.found
                      ? _LiveStatusCard(
                          booking: widget.booking,
                          isCancelling: _isCancelling,
                          onCancel: _cancel,
                        )
                      : _StatusCard(
                          found: false,
                          accent: accent,
                          isCancelling: _isCancelling,
                          onCancel: _cancel,
                        ),
                  const SizedBox(height: 12),
                  _TripDetailsCard(
                    booking: widget.booking,
                    onTapPickup: () => _focus(pickup, _pickupId),
                    onTapDestination:
                        dest == null ? null : () => _focus(dest, _destId),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
class _LiveStatusCard extends StatelessWidget {
  const _LiveStatusCard({
    required this.booking,
    required this.isCancelling,
    required this.onCancel,
  });

  final TransportBooking booking;
  final bool isCancelling;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final onTrip = booking.status == 'in_progress';
    final canCancel = !onTrip;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(
              onTrip ? 'Dalam perjalanan' : 'Driver dalam perjalanan',
              key: ValueKey(onTrip),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
                color: KhidmaColors.ink,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            onTrip
                ? 'Selamat sampai ke destinasi.'
                : 'Sila bersedia di lokasi pickup.',
            style: TextStyle(color: KhidmaColors.mutedInk, fontSize: 13),
          ),
          const SizedBox(height: 14),
          TripStepper(status: booking.status),
          if (booking.driverId != null) ...[
            const SizedBox(height: 16),
            PersonChip(
              userId: booking.driverId!,
              subtitle: 'Perodua Myvi · ABC 1234',
              radius: 22,
              trailing: IconButton.filledTonal(
                icon: const Icon(Icons.info_outline),
                tooltip: 'Butiran',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BookingDetailPage(
                      bookingId: booking.id,
                      isDriver: false,
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (!onTrip && booking.driverId != null) ...[
            const SizedBox(height: 12),
            LiveDriverDistanceCard(
              driverId: booking.driverId!,
              targetLat: booking.pickupLat,
              targetLng: booking.pickupLng,
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              if (onTrip)
                Expanded(
                  child: SosButton(
                    referenceType: 'transport_booking',
                    referenceId: booking.id,
                  ),
                ),
              if (canCancel)
                Expanded(
                  child: OutlinedButton(
                    onPressed: isCancelling ? null : onCancel,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompletedView extends StatelessWidget {
  const _CompletedView({required this.booking});
  final TransportBooking booking;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle_rounded, size: 72, color: _green),
            const SizedBox(height: 16),
            Text(
              'Trip selesai',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${booking.pickupName} → ${booking.destinationName}',
              textAlign: TextAlign.center,
              style: TextStyle(color: KhidmaColors.mutedInk),
            ),
            const SizedBox(height: 18),
            Text(
              'RM ${booking.fare.toStringAsFixed(2)}',
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w900,
                color: KhidmaColors.ink,
              ),
            ),
            Text(
              booking.paymentStatus == 'paid' ? 'Sudah dibayar' : 'Belum dibayar',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: booking.paymentStatus == 'paid'
                    ? Colors.green
                    : Colors.orange,
              ),
            ),
            const SizedBox(height: 28),
            if (booking.paymentStatus != 'paid')
              FilledButton(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BookingDetailPage(
                      bookingId: booking.id,
                      isDriver: false,
                    ),
                  ),
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: const Text('Bayar sekarang'),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Tutup'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.found,
    required this.accent,
    required this.isCancelling,
    required this.onCancel,
  });

  final bool found;
  final Color accent;
  final bool isCancelling;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(
              found ? 'Driver found!' : 'Your ride is booked',
              key: ValueKey(found),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
                color: KhidmaColors.ink,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            found
                ? 'Driver dah terima trip kau. Bersedia untuk pickup.'
                : 'Tunggu sekejap, kami sedang cari driver terbaik untuk trip kau.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: KhidmaColors.mutedInk,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 6,
              child: LinearProgressIndicator(
                value: found ? 1 : null,
                backgroundColor: const Color(0xFFE6EAE7),
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
          ),
          if (!found) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: isCancelling ? null : onCancel,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: isCancelling
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(
                        'Cancel booking',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TripDetailsCard extends StatelessWidget {
  const _TripDetailsCard({
    required this.booking,
    required this.onTapPickup,
    required this.onTapDestination,
  });

  final TransportBooking booking;
  final VoidCallback onTapPickup;
  final VoidCallback? onTapDestination;

  String _formatTime(DateTime dt) {
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour >= 12 ? 'pm' : 'am';
    final minute = dt.minute.toString().padLeft(2, '0');
    final time = '$hour12:$minute$period';

    final now = DateTime.now();
    final isToday =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    if (isToday) return time;

    const months = [
      'Jan', 'Feb', 'Mac', 'Apr', 'Mei', 'Jun',
      'Jul', 'Ogo', 'Sep', 'Okt', 'Nov', 'Dis',
    ];
    return '${dt.day} ${months[dt.month - 1]}, $time';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Trip details',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: KhidmaColors.ink,
            ),
          ),
          const SizedBox(height: 14),
          _DetailRow(
            dotColor: _blue,
            title: booking.pickupName,
            subtitle: 'Pickup',
            trailing: _formatTime(booking.scheduledAt.toLocal()),
            onTap: onTapPickup,
          ),
          const SizedBox(height: 8),
          _DetailRow(
            dotColor: _green,
            title: booking.destinationName,
            subtitle: 'Destination',
            trailing: '${booking.distanceKm.toStringAsFixed(1)} km',
            onTap: onTapDestination,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(Icons.payments_outlined, size: 20),
              const SizedBox(width: 8),
              Text(
                'Anggaran tambang',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: KhidmaColors.ink,
                ),
              ),
              const Spacer(),
              Text(
                'RM ${booking.fare.toStringAsFixed(2)}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: KhidmaColors.ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.dotColor,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });

  final Color dotColor;
  final String title;
  final String subtitle;
  final String trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF1F3F6),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: dotColor, width: 3),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: KhidmaColors.ink,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: KhidmaColors.mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                trailing,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: KhidmaColors.mutedInk,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 8),
                Icon(Icons.my_location_rounded, size: 20, color: dotColor),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CancelledView extends StatelessWidget {
  const _CancelledView();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cancel_outlined, size: 56, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                'Booking dibatalkan.',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Kembali'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}