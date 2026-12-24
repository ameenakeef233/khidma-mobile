import 'dart:async';

import 'package:flutter/material.dart';

import '../models/carpool_ride.dart';
import '../services/carpool_service.dart';
import 'khidma_design.dart';
import 'page_refresh.dart';
import 'rated_profile_name.dart';

class TransportDepartures extends StatefulWidget {
  const TransportDepartures({
    super.key,
    required this.onBrowse,
    required this.onRide,
    this.service,
    this.now,
  });
  final VoidCallback onBrowse;
  final ValueChanged<CarpoolRide> onRide;
  final CarpoolService? service;
  final DateTime Function()? now;

  @override
  State<TransportDepartures> createState() => _TransportDeparturesState();
}

class _TransportDeparturesState extends State<TransportDepartures> {
  late final _service = widget.service ?? CarpoolService();
  int _generation = 0;
  int? _selectedDay;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() {});
      }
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
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          const Text('Carpool board', style: KhidmaLayout.sectionTitle),
          TextButton(onPressed: widget.onBrowse, child: const Text('View all')),
        ],
      ),
      Text(
        'Find a seat going your way.',
        style: TextStyle(fontSize: 13, color: context.khidma.mutedInk),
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
              'Try again to see the latest available seats.',
              TextButton.icon(
                onPressed: () => setState(() => _generation++),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry departures'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: LinearProgressIndicator(),
            );
          }
          final now = (widget.now?.call() ?? DateTime.now()).toLocal();
          final today = DateUtils.dateOnly(now);
          final tomorrow = DateTime(today.year, today.month, today.day + 1);
          final dayAfter = DateTime(today.year, today.month, today.day + 2);
          final available =
              snapshot.data!
                  .where(
                    (ride) =>
                        ride.driverId != _service.currentUserId &&
                        ride.canJoin(now) &&
                        ride.departureAt.isBefore(dayAfter) &&
                        ride.pricePerSeat.isFinite &&
                        ride.pricePerSeat >= 0,
                  )
                  .toList()
                ..sort((a, b) => a.departureAt.compareTo(b.departureAt));
          final days = [
            available
                .where((ride) => ride.departureAt.isBefore(tomorrow))
                .toList(),
            available
                .where((ride) => !ride.departureAt.isBefore(tomorrow))
                .toList(),
          ];
          final selected =
              _selectedDay ?? (days[0].isEmpty && days[1].isNotEmpty ? 1 : 0);
          final rides = days[selected];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (available.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var day = 0; day < 2; day++)
                      ChoiceChip(
                        key: ValueKey('carpool-day-$day'),
                        showCheckmark: false,
                        selected: day == selected,
                        selectedColor: context.khidma.actionSurface,
                        backgroundColor: context.khidma.card,
                        side: BorderSide(
                          color: day == selected
                              ? Colors.transparent
                              : context.khidma.softGreen,
                        ),
                        labelStyle: TextStyle(
                          color: day == selected
                              ? Colors.white
                              : context.khidma.ink,
                          fontWeight: FontWeight.w600,
                        ),
                        label: Text(
                          '${day == 0 ? 'Today' : 'Tomorrow'} · ${days[day].length}',
                        ),
                        onSelected: (_) => setState(() => _selectedDay = day),
                      ),
                  ],
                ),
              if (available.isNotEmpty) const SizedBox(height: 12),
              if (rides.isEmpty)
                _state(
                  Icons.event_seat_outlined,
                  available.isEmpty
                      ? 'No upcoming carpools'
                      : 'No carpools ${selected == 0 ? 'today' : 'tomorrow'}',
                  available.isEmpty
                      ? 'Browse other dates or choose a private ride above.'
                      : 'Try ${selected == 0 ? 'Tomorrow' : 'Today'} for available seats.',
                  TextButton(
                    onPressed: widget.onBrowse,
                    child: const Text('Browse carpools'),
                  ),
                )
              else ...[
                for (final ride in rides.take(3))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _DepartureCard(
                      ride: ride,
                      now: now,
                      onTap: () => widget.onRide(ride),
                    ),
                  ),
                if (rides.length > 3)
                  TextButton.icon(
                    onPressed: widget.onBrowse,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    label: Text('See all ${rides.length} rides'),
                  ),
              ],
            ],
          );
        },
      ),
    ],
  );

  Widget _state(IconData icon, String title, String message, Widget action) =>
      Material(
        color: context.khidma.card,
        borderRadius: KhidmaLayout.smallRadius,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, color: context.khidma.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      message,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.khidma.mutedInk,
                        height: 1.5,
                      ),
                    ),
                    action,
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _DepartureCard extends StatelessWidget {
  const _DepartureCard({
    required this.ride,
    required this.now,
    required this.onTap,
  });
  final CarpoolRide ride;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = ride.departureAt.toLocal();
    final minutes = ride.departureAt.difference(now).inMinutes;
    final today = DateUtils.isSameDay(date, now);
    final departure = today && minutes < 60
        ? 'In $minutes min'
        : '${today ? 'Today' : 'Tomorrow'} · ${TimeOfDay.fromDateTime(date).format(context)}';
    return Material(
      color: context.khidma.card,
      shape: RoundedRectangleBorder(
        borderRadius: KhidmaLayout.cardRadius,
        side: BorderSide(color: context.khidma.softGreen),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 16,
                        color: context.khidma.accent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          departure,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: context.khidma.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'RM ${ride.pricePerSeat.toStringAsFixed(2)} / seat',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                ride.destinationName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.trip_origin_rounded,
                    size: 16,
                    color: context.khidma.mutedInk,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'From ${ride.pickupName}',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: context.khidma.mutedInk,
                      ),
                    ),
                  ),
                ],
              ),
              if (ride.driverReputation != null) ...[
                const SizedBox(height: 10),
                RatedProfileName(
                  userId: ride.driverId,
                  role: 'driver',
                  reputation: ride.driverReputation,
                  compact: true,
                ),
              ],
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1),
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.event_seat_outlined,
                        size: 16,
                        color: context.khidma.accent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${ride.seatsRemaining} ${ride.seatsRemaining == 1 ? 'seat' : 'seats'} left',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.khidma.mutedInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View ride',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                      SizedBox(width: 6),
                      Icon(Icons.arrow_forward_rounded, size: 16),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
