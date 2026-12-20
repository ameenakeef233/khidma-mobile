import '../widgets/page_refresh.dart';
import '../widgets/job_handoff_widgets.dart';
import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';
import '../widgets/service_state.dart';

import 'package:flutter/material.dart';

import '../models/carpool_booking.dart';
import '../models/carpool_ride.dart';
import '../services/carpool_service.dart';
import '../services/profile_service.dart';
import '../widgets/khidma_design.dart';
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

  @override
  Widget build(BuildContext context) {
    if (AppModeService.currentMode != AppMode.driver) {
      return const ModeRestrictedPage(requiredMode: AppMode.driver);
    }
    return Scaffold(
      appBar: AppBar(actions: const [], title: const Text('Carpool slot')),
      body: PageRefresh(
        child: RecoverableStreamBuilder<CarpoolRide?>(
          createStream: () => _service.watchRide(widget.rideId),
          builder: (context, rideSnap) {
            final ride = rideSnap.data;
            if (ride == null) {
              return rideSnap.connectionState == ConnectionState.waiting
                  ? const Center(child: CircularProgressIndicator())
                  : const ServiceState(
                      icon: Icons.directions_car_outlined,
                      title: 'Ride unavailable',
                      message: 'This ride may have ended or been removed.',
                    );
            }
            final joined = ride.totalSeats - ride.seatsRemaining;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: context.khidma.card,
                    borderRadius: KhidmaLayout.cardRadius,
                    boxShadow: KhidmaLayout.cardShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${ride.pickupName} → ${ride.destinationName}',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '$joined/${ride.totalSeats}',
                            style: Theme.of(context).textTheme.displaySmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: context.khidma.primary,
                                ),
                          ),
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              'seats filled · ${ride.status}',
                              style: TextStyle(color: context.khidma.mutedInk),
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
                if (ride.isPreStart)
                  JobHandoffButton(kind: 'carpool', jobId: ride.id),
                const SizedBox(height: 12),
                Text(
                  'Passengers',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                RecoverableStreamBuilder<List<CarpoolBooking>>(
                  createStream: () =>
                      _service.watchBookingsForRide(widget.rideId),
                  builder: (context, snap) {
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final all = snap.data!;
                    if (all.isEmpty) {
                      return Text(
                        'No passengers yet.',
                        style: TextStyle(color: context.khidma.mutedInk),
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
          color: context.khidma.card,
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
                  '$name · ${b.seatsRequested} ${b.seatsRequested == 1 ? 'seat' : 'seats'}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${b.status} · ${b.paymentStatus}',
                  style: TextStyle(
                    color: context.khidma.mutedInk,
                    fontSize: 12,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
