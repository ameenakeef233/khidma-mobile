import 'package:flutter/material.dart';

import '../models/carpool_booking.dart';
import '../models/carpool_ride.dart';
import '../services/carpool_service.dart';
import '../services/profile_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/app_overlay.dart';
import 'carpool_ride_detail_page.dart';

class CarpoolSlotPassengersPage extends StatefulWidget {
  const CarpoolSlotPassengersPage({super.key, required this.rideId});

  final String rideId;

  @override
  State<CarpoolSlotPassengersPage> createState() =>
      _CarpoolSlotPassengersPageState();
}

class _CarpoolSlotPassengersPageState extends State<CarpoolSlotPassengersPage> {
  final _service = CarpoolService();
  final _profiles = ProfileService();
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await AppOverlay.run('Updating carpool request...', action);
      if (mounted) await AppOverlay.success('Request updated');
    } on CarpoolException catch (e) {
      if (mounted) await AppOverlay.error('Unable to update request', e.message);
    } catch (e) {
      if (mounted) await AppOverlay.error('Something went wrong', e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Carpool slot')),
      body: StreamBuilder<CarpoolRide?>(
        stream: _service.watchRide(widget.rideId),
        builder: (context, rideSnap) {
          final ride = rideSnap.data;
          if (ride == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final joined = ride.totalSeats - ride.seatsRemaining;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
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
                    Text(
                      '${ride.pickupName} → ${ride.destinationName}',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '$joined/${ride.totalSeats}',
                          style: Theme.of(context)
                              .textTheme
                              .displaySmall
                              ?.copyWith(
                                fontWeight: FontWeight.w900,
                                color: KhidmaColors.primary,
                              ),
                        ),
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'seat diisi · ${ride.status}',
                            style: TextStyle(color: KhidmaColors.mutedInk),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ride.totalSeats == 0
                            ? 0
                            : joined / ride.totalSeats,
                        minHeight: 8,
                        backgroundColor: const Color(0xFFE6EAE7),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                CarpoolRideDetailPage(rideId: ride.id),
                          ),
                        ),
                        child: const Text('Edit / cancel ride'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Passengers',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              StreamBuilder<List<CarpoolBooking>>(
                stream: _service.watchBookingsForRide(widget.rideId),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final all = snap.data!;
                  if (all.isEmpty) {
                    return Text(
                      'Belum ada yang join.',
                      style: TextStyle(color: KhidmaColors.mutedInk),
                    );
                  }
                  return Column(
                    children: all.map((b) => _passengerCard(b)).toList(),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _passengerCard(CarpoolBooking b) {
    final inactive = b.status == 'rejected' || b.status == 'cancelled';
    return Opacity(
      opacity: inactive ? 0.5 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: KhidmaColors.card,
          borderRadius: KhidmaLayout.smallRadius,
          boxShadow: KhidmaLayout.cardShadow,
        ),
        child: FutureBuilder<ProfileInfo?>(
          future: _profiles.getProfile(b.riderId),
          builder: (context, snap) {
            final name = snap.data?.name ?? '...';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$name · ${b.seatsRequested} seat',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${b.status} · ${b.paymentStatus}',
                  style: TextStyle(color: KhidmaColors.mutedInk, fontSize: 12),
                ),
                if (b.status == 'pending') ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed:
                              _busy ? null : () => _run(() => _service.rejectBooking(b.id)),
                          child: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed:
                              _busy ? null : () => _run(() => _service.acceptBooking(b)),
                          child: const Text('Accept'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}