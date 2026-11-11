import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/carpool_booking.dart';
import '../models/carpool_ride.dart';
import '../services/carpool_service.dart';
import '../services/payment_service.dart';
import '../services/profile_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/app_overlay.dart';
import 'carpool_chat_page.dart';
import '../widgets/live_driver_distance_card.dart';
import '../widgets/sos_button.dart';
import 'edit_carpool_ride_page.dart';
import '../widgets/trip_ui.dart';

class CarpoolRideDetailPage extends StatefulWidget {
  const CarpoolRideDetailPage({super.key, required this.rideId});

  final String rideId;

  @override
  State<CarpoolRideDetailPage> createState() => _CarpoolRideDetailPageState();
}

class _CarpoolRideDetailPageState extends State<CarpoolRideDetailPage> {
  final _carpoolService = CarpoolService();
  final _profileService = ProfileService();
  final _paymentService = PaymentService();
  bool _isBusy = false;

  String? get _myId => Supabase.instance.client.auth.currentUser?.id;

  String _formatDateTime(DateTime dt) {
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
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    final minute = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} · $hour12:$minute $period';
  }

  Future<void> _requestSeats(CarpoolRide ride) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Request Seat'),
        content: const Text(
          'Request 1 seat untuk ride ini? Setiap request hanya untuk 1 orang (tak boleh bawa kawan).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hantar Request'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await AppOverlay.run(
        'Sending seat request...',
        () => _carpoolService.requestBooking(rideId: ride.id, seats: 1),
      );
      if (mounted) {
        await AppOverlay.success(
          'Request sent',
          'Tunggu driver approve permintaan seat kau.',
        );
      }
    } on CarpoolException catch (error) {
      if (mounted) await AppOverlay.error('Unable to send request', error.message);
    } catch (error) {
      if (mounted) await AppOverlay.error('Something went wrong', error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _accept(CarpoolBooking booking) async {
    setState(() => _isBusy = true);
    try {
      await AppOverlay.run(
        'Accepting seat request...',
        () => _carpoolService.acceptBooking(booking),
      );
      if (mounted) await AppOverlay.success('Request accepted', 'Seat request has been approved.');
    } on CarpoolException catch (error) {
      if (mounted) await AppOverlay.error('Carpool action failed', error.message);
    } catch (error) {
      if (mounted) await AppOverlay.error('Something went wrong', error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _reject(String bookingId) async {
    setState(() => _isBusy = true);
    try {
      await AppOverlay.run(
        'Rejecting seat request...',
        () => _carpoolService.rejectBooking(bookingId),
      );
      if (mounted) await AppOverlay.info('Request rejected');
    } on CarpoolException catch (error) {
      if (mounted) await AppOverlay.error('Unable to reject request', error.message);
    } catch (error) {
      if (mounted) await AppOverlay.error('Something went wrong', error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _markPaid(String bookingId) async {
    try {
      await AppOverlay.run(
        'Updating payment status...',
        () => _carpoolService.markBookingAsPaid(bookingId),
      );
      if (mounted) await AppOverlay.success('Payment updated', 'Booking marked as paid.');
    } on CarpoolException catch (error) {
      if (mounted) await AppOverlay.error('Unable to update payment', error.message);
    } catch (error) {
      if (mounted) await AppOverlay.error('Something went wrong', error.toString());
    }
  }

  Future<void> _payNow(CarpoolBooking booking, CarpoolRide ride) async {
    setState(() => _isBusy = true);
    try {
      await AppOverlay.run(
        'Preparing payment...',
        () async {
          final total = ride.pricePerSeat * booking.seatsRequested;
          final url = await _paymentService.createPaymentUrl(
            bookingId: 'carpool:${booking.id}',
            fare: total,
          );
          final uri = Uri.parse(url);
          if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
            throw const PaymentException('Tidak dapat membuka pautan bayaran.');
          }
        },
      );
      if (mounted) await AppOverlay.info('Payment page opened', 'Complete your payment to confirm the booking.');
    } on PaymentException catch (error) {
      if (mounted) await AppOverlay.error('Unable to open payment', error.message);
    } catch (error) {
      if (mounted) await AppOverlay.error('Something went wrong', error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KhidmaColors.background,
      appBar: AppBar(title: const Text('Ride details')),
      body: StreamBuilder<CarpoolRide?>(
        stream: _carpoolService.watchRide(widget.rideId),
        builder: (context, rideSnapshot) {
          final ride = rideSnapshot.data;
          if (ride == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final isDriverOfRide = ride.driverId == _myId;
          final joined = ride.totalSeats - ride.seatsRemaining;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              // Kad utama: driver + route
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: KhidmaColors.card,
                  borderRadius: KhidmaLayout.cardRadius,
                  boxShadow: KhidmaLayout.cardShadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: PersonChip(
                            userId: ride.driverId,
                            subtitle: isDriverOfRide ? 'Kau (driver)' : 'Driver',
                            radius: 26,
                          ),
                        ),
                        StatusChip(ride.status),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Divider(height: 1),
                    ),
                    RouteBlock(
                      pickup: ride.pickupName,
                      destination: ride.destinationName,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3 info tile
              Row(
                children: [
                  Expanded(
                    child: _InfoTile(
                      icon: Icons.schedule,
                      label: 'Departure',
                      value: _formatDateTime(ride.departureAt),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _InfoTile(
                      icon: Icons.payments_outlined,
                      label: 'Price',
                      value: 'RM ${ride.pricePerSeat.toStringAsFixed(2)}/seat',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Seats
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: KhidmaColors.card,
                  borderRadius: KhidmaLayout.smallRadius,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.event_seat_outlined,
                          size: 18,
                          color: KhidmaColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$joined/${ride.totalSeats} seat diisi',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: KhidmaColors.primary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          ride.seatsRemaining == 0
                              ? 'Penuh'
                              : '${ride.seatsRemaining} baki',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: ride.seatsRemaining == 0
                                ? Colors.red
                                : KhidmaColors.mutedInk,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SeatMeter(joined: joined, total: ride.totalSeats),
                  ],
                ),
              ),

              if (ride.notes != null && ride.notes!.isNotEmpty) ...[
                const SizedBox(height: 10),
                _InfoTile(
                  icon: Icons.sticky_note_2_outlined,
                  label: 'Notes',
                  value: ride.notes!,
                ),
              ],
              const SizedBox(height: 20),

              if (isDriverOfRide) ...[
                if (ride.status == 'open') ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.close, color: Colors.red),
                          label: const Text(
                            'Cancel ride',
                            style: TextStyle(color: Colors.red),
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Cancel Ride'),
                                content: const Text(
                                  'Padam/cancel ride ni? Rider yang dah request akan dapat notification.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Batal'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.red,
                                    ),
                                    child: const Text('Cancel Ride'),
                                  ),
                                ],
                              ),
                            );
                            if (confirm == true) {
                              try {
                                await AppOverlay.run(
                                  'Cancelling ride...',
                                  () => _carpoolService.cancelRide(ride.id),
                                );
                                if (context.mounted) {
                                  await AppOverlay.success('Ride cancelled');
                                  if (context.mounted) Navigator.pop(context);
                                }
                              } catch (error) {
                                if (context.mounted) {
                                  await AppOverlay.error('Unable to cancel ride', error.toString());
                                }
                              }
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Edit ride'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EditCarpoolRidePage(ride: ride),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
                _DriverRequestsSection(
                  rideId: ride.id,
                  carpoolService: _carpoolService,
                  profileService: _profileService,
                  isBusy: _isBusy,
                  onAccept: _accept,
                  onReject: _reject,
                  onMarkPaid: _markPaid,
                ),
              ] else
                _RiderRequestSection(
                  ride: ride,
                  carpoolService: _carpoolService,
                  profileService: _profileService,
                  isBusy: _isBusy,
                  onRequestSeats: () => _requestSeats(ride),
                  onPayNow: (booking) => _payNow(booking, ride),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KhidmaColors.card,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: KhidmaColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 12, color: KhidmaColors.mutedInk),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: KhidmaColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
class _DriverRequestsSection extends StatelessWidget {
  const _DriverRequestsSection({
    required this.rideId,
    required this.carpoolService,
    required this.profileService,
    required this.isBusy,
    required this.onAccept,
    required this.onReject,
    required this.onMarkPaid,
  });

  final String rideId;
  final CarpoolService carpoolService;
  final ProfileService profileService;
  final bool isBusy;
  final ValueChanged<CarpoolBooking> onAccept;
  final ValueChanged<String> onReject;
  final ValueChanged<String> onMarkPaid;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CarpoolBooking>>(
      stream: carpoolService.watchBookingsForRide(rideId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final bookings = snapshot.data!;
        if (bookings.isEmpty) {
          return Text(
            'Belum ada request lagi.',
            style: TextStyle(color: KhidmaColors.mutedInk),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Seat Requests',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            ...bookings.map(
              (booking) => FutureBuilder<ProfileInfo?>(
                future: profileService.getProfile(booking.riderId),
                builder: (context, profileSnapshot) {
                  final riderName = profileSnapshot.data?.name ?? '...';
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: KhidmaColors.card,
                      borderRadius: KhidmaLayout.smallRadius,
                      boxShadow: KhidmaLayout.cardShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '$riderName · ${booking.seatsRequested} seat',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.chat_bubble_outline),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => CarpoolChatPage(
                                      bookingId: booking.id,
                                      otherPartyName: riderName,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                        Text(
                          'Status: ${booking.status} · ${booking.paymentStatus}',
                          style: TextStyle(
                            fontSize: 12,
                            color: KhidmaColors.mutedInk,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (booking.status == 'pending')
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: isBusy
                                      ? null
                                      : () => onReject(booking.id),
                                  child: const Text('Reject'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton(
                                  onPressed: isBusy
                                      ? null
                                      : () => onAccept(booking),
                                  child: const Text('Accept'),
                                ),
                              ),
                            ],
                          )
                        else if (booking.status == 'accepted' &&
                            booking.paymentStatus != 'paid')
                          SizedBox(
                            width: double.infinity,
                            child: TextButton(
                              onPressed: () => onMarkPaid(booking.id),
                              child: const Text('Mark as Paid (cash)'),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RiderRequestSection extends StatelessWidget {
  const _RiderRequestSection({
    required this.ride,
    required this.carpoolService,
    required this.profileService,
    required this.isBusy,
    required this.onRequestSeats,
    required this.onPayNow,
  });

  final CarpoolRide ride;
  final CarpoolService carpoolService;
  final ProfileService profileService;
  final bool isBusy;
  final VoidCallback onRequestSeats;
  final ValueChanged<CarpoolBooking> onPayNow;

  Widget _banner(IconData icon, Color color, String title, String sub) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.w800, color: color),
                ),
                Text(sub, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<CarpoolBooking?>(
      stream: carpoolService.watchMyBookingForRide(ride.id),
      builder: (context, snapshot) {
        final my = snapshot.data;
        final full = ride.seatsRemaining == 0;

        if (my == null) {
          return FilledButton.icon(
            icon: const Icon(Icons.event_seat_outlined),
            label: Text(full ? 'Ride penuh' : 'Request 1 seat'),
            onPressed: (isBusy || full) ? null : onRequestSeats,
            style: FilledButton.styleFrom(
              backgroundColor: KhidmaColors.primary,
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(fontWeight: FontWeight.w800),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (my.status == 'pending') ...[
              _banner(
                Icons.hourglass_top_rounded,
                Colors.orange,
                'Menunggu driver',
                'Request kau dah dihantar. Kami akan bagitahu bila diluluskan.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.close, color: Colors.red),
                label: const Text(
                  'Cancel request',
                  style: TextStyle(color: Colors.red),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () => carpoolService.cancelBooking(my.id),
              ),
            ],
            if (my.status == 'rejected' || my.status == 'cancelled')
              _banner(
                Icons.cancel_outlined,
                Colors.red,
                my.status == 'rejected' ? 'Request ditolak' : 'Request dibatalkan',
                'Kau boleh cari ride lain.',
              ),
            if (my.status == 'accepted') ...[
              _banner(
                Icons.check_circle_outline,
                Colors.green,
                'Seat confirmed',
                'Driver dah luluskan. Bersedia untuk pickup.',
              ),
              const SizedBox(height: 12),
              LiveDriverDistanceCard(
                driverId: ride.driverId,
                targetLat: ride.pickupLat,
                targetLng: ride.pickupLng,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Chat with driver'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () async {
                  final driver = await profileService.getProfile(ride.driverId);
                  if (context.mounted) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CarpoolChatPage(
                          bookingId: my.id,
                          otherPartyName: driver?.name ?? 'Driver',
                        ),
                      ),
                    );
                  }
                },
              ),
              if (my.paymentStatus != 'paid') ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  icon: const Icon(Icons.payment),
                  label: const Text('Pay now'),
                  onPressed: isBusy ? null : () => onPayNow(my),
                  style: FilledButton.styleFrom(
                    backgroundColor: KhidmaColors.primary,
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SosButton(referenceType: 'carpool_ride', referenceId: ride.id),
            ],
          ],
        );
      },
    );
  }
}
