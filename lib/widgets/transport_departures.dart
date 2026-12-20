import 'page_refresh.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../models/carpool_ride.dart';
import '../services/carpool_service.dart';
import 'khidma_design.dart';
import 'rated_profile_name.dart';

class TransportDepartures extends StatefulWidget {
  const TransportDepartures({
    super.key,
    required this.onBrowse,
    required this.onRide,
    this.service,
  });
  final VoidCallback onBrowse;
  final ValueChanged<CarpoolRide> onRide;
  final CarpoolService? service;
  @override
  State<TransportDepartures> createState() => _TransportDeparturesState();
}

class _TransportDeparturesState extends State<TransportDepartures> {
  late final _service = widget.service ?? CarpoolService();
  int _generation = 0;
  Timer? _tick;
  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Departing soon',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -.5,
              ),
            ),
          ),
          TextButton(onPressed: widget.onBrowse, child: const Text('View all')),
        ],
      ),
      Text(
        'Shared rides in the next 24 hours',
        style: TextStyle(color: context.khidma.mutedInk),
      ),
      const SizedBox(height: 14),
      RefreshStreamBuilder<List<CarpoolRide>>(
        streamKey: _generation,
        createStream: _service.watchAvailableRides,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _state(
              Icons.wifi_off_outlined,
              'Couldn’t check departures',
              'Your ride options are still available above.',
              TextButton.icon(
                onPressed: () => setState(() => _generation++),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry departures'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: LinearProgressIndicator(),
            );
          }
          final now = DateTime.now();
          final rides =
              snapshot.data!
                  .where(
                    (r) =>
                        r.driverId != _service.currentUserId &&
                        r.canJoin(now) &&
                        !r.departureAt.isAfter(
                          now.add(const Duration(hours: 24)),
                        ) &&
                        r.pricePerSeat.isFinite &&
                        r.pricePerSeat >= 0,
                  )
                  .toList()
                ..sort((a, b) => a.departureAt.compareTo(b.departureAt));
          if (rides.isEmpty) {
            return _state(
              Icons.event_seat_outlined,
              'Your next shared ride is on its way.',
              'No available departures in the next 24 hours. Explore later dates or choose a solo ride.',
              TextButton(
                onPressed: widget.onBrowse,
                child: const Text('Explore carpools'),
              ),
            );
          }
          return Column(
            children: [
              for (final ride in rides.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _DepartureCard(
                    ride: ride,
                    onTap: () => widget.onRide(ride),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
  Widget _state(IconData icon, String title, String message, Widget action) =>
      KhidmaMenuCard(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: context.khidma.accent),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                style: TextStyle(color: context.khidma.mutedInk, height: 1.5),
              ),
              const SizedBox(height: 8),
              action,
            ],
          ),
        ),
      );
}

class _DepartureCard extends StatelessWidget {
  const _DepartureCard({required this.ride, required this.onTap});
  final CarpoolRide ride;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final date = ride.departureAt.toLocal();
    final now = DateTime.now();
    final today = DateUtils.isSameDay(date, now);
    final day = today
        ? 'Today'
        : DateUtils.isSameDay(date, now.add(const Duration(days: 1)))
        ? 'Tomorrow'
        : MaterialLocalizations.of(context).formatShortDate(date);
    return KhidmaMenuCard(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    '$day · ${TimeOfDay.fromDateTime(date).format(context)}',
                    style: TextStyle(
                      color: context.khidma.accent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'RM ${ride.pricePerSeat.toStringAsFixed(2)} / seat',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              if (ride.driverReputation != null)
                RatedProfileName(
                  userId: ride.driverId,
                  role: 'driver',
                  reputation: ride.driverReputation,
                ),
              const SizedBox(height: 14),
              _stop(Icons.trip_origin, ride.pickupName),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Container(
                  height: 12,
                  width: 1,
                  color: context.khidma.softGreen,
                  alignment: Alignment.centerLeft,
                ),
              ),
              _stop(Icons.location_on_outlined, ride.destinationName),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    Icons.event_seat_outlined,
                    size: 17,
                    color: context.khidma.mutedInk,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${ride.seatsRemaining} ${ride.seatsRemaining == 1 ? 'seat' : 'seats'} left',
                      style: TextStyle(
                        color: context.khidma.mutedInk,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const Text(
                    'Review ride',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.arrow_forward, size: 16),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stop(IconData icon, String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 18, color: KhidmaColors.accent),
      const SizedBox(width: 10),
      Expanded(
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    ],
  );
}
