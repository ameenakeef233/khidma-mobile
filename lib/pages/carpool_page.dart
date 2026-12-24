import '../widgets/page_refresh.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../models/carpool_ride.dart';
import '../models/selected_location.dart';
import '../services/app_mode_service.dart';
import '../services/booking_service.dart';
import '../services/carpool_service.dart';
import '../services/destination_carpool_service.dart';
import '../services/places_service.dart';
import '../widgets/active_trip_card.dart';
import '../widgets/app_mode_host.dart';
import '../widgets/khidma_design.dart';
import '../widgets/location_autocomplete_field.dart';
import '../widgets/passenger_journey_gate.dart';
import '../widgets/service_state.dart';
import '../widgets/rated_profile_name.dart';
import 'carpool_ride_detail_page.dart';
import 'transportpage.dart';

class CarpoolPage extends StatefulWidget {
  const CarpoolPage({
    super.key,
    this.initialDestination,
    this.initialSuggestions,
    this.carpoolService,
    this.bookingService,
    this.placesService,
    this.onSolo,
    this.onRide,
  });
  final SelectedLocation? initialDestination;
  final List<DestinationCarpoolMatch>? initialSuggestions;
  final CarpoolService? carpoolService;
  final BookingService? bookingService;
  final PlacesService? placesService;
  final ValueChanged<SelectedLocation?>? onSolo;
  final ValueChanged<CarpoolRide>? onRide;
  @override
  State<CarpoolPage> createState() => _CarpoolPageState();
}

class _CarpoolPageState extends State<CarpoolPage> {
  late final _service = widget.carpoolService ?? CarpoolService();
  late SelectedLocation? _destination = widget.initialDestination;
  int _ridesGeneration = 0;
  bool _nextDay = true;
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

  void _solo() {
    if (widget.onSolo != null) {
      widget.onSolo!(_destination);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TransportPage(initialDestination: _destination),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (AppModeService.currentMode == AppMode.driver) {
      return const ModeRestrictedPage(requiredMode: AppMode.normal);
    }
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(title: const Text('Carpool'), actions: const []),
      body: PageRefresh(
        child: PassengerJourneyGate(
          bookingService: widget.bookingService,
          carpoolService: _service,
          builder: (context, active) {
            if (active != null) return ActiveTripLockView(booking: active);
            return RefreshStreamBuilder<List<CarpoolRide>>(
              streamKey: _ridesGeneration,
              createStream: _service.watchAvailableRides,
              initialData: widget.initialSuggestions
                  ?.map((m) => m.ride)
                  .toList(),
              builder: (context, snapshot) {
                final now = DateTime.now();
                final available = (snapshot.data ?? [])
                    .where(
                      (r) =>
                          r.driverId != _service.currentUserId &&
                          r.canJoin(now),
                    )
                    .toList();
                final matches = _destination == null
                    ? null
                    : rankDestinationCarpools(
                        available,
                        _destination!,
                        now: now,
                        excludeDriverId: _service.currentUserId,
                        departureWindow: _nextDay
                            ? const Duration(hours: 24)
                            : null,
                      );
                final rides =
                    matches?.map((m) => m.ride).toList() ??
                    available
                        .where(
                          (r) =>
                              !_nextDay ||
                              !r.departureAt.isAfter(
                                now.add(const Duration(hours: 24)),
                              ),
                        )
                        .toList();
                final distances = {
                  for (final m in matches ?? <DestinationCarpoolMatch>[])
                    m.ride.id: m.dropoffDistanceKm,
                };
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    const Text(
                      'Seats going your way.',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.7,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Compare departure times, pickup points and the price per seat before you join.',
                      style: TextStyle(
                        color: context.khidma.mutedInk,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    LocationAutocompleteField(
                      label: 'Where are you heading?',
                      showCurrentLocation: false,
                      icon: Icons.location_on_outlined,
                      selectedLocation: _destination,
                      placesService: widget.placesService,
                      searchLatitude: 2.2213407,
                      searchLongitude: 102.4531015,
                      onChanged: () {
                        if (_destination != null) {
                          setState(() => _destination = null);
                        }
                      },
                      onSelected: (place) =>
                          setState(() => _destination = place),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        ChoiceChip(
                          label: const Text('Next 24 hours'),
                          selected: _nextDay,
                          onSelected: (_) => setState(() => _nextDay = true),
                        ),
                        ChoiceChip(
                          label: const Text('Any upcoming'),
                          selected: !_nextDay,
                          onSelected: (_) => setState(() => _nextDay = false),
                        ),
                        if (_destination != null)
                          ActionChip(
                            avatar: const Icon(Icons.close, size: 16),
                            label: const Text('All destinations'),
                            onPressed: () =>
                                setState(() => _destination = null),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    if (snapshot.hasError)
                      ServiceState(
                        icon: Icons.wifi_off_outlined,
                        title: 'Couldn’t load carpools',
                        message:
                            'Your destination is saved. Retry or choose a private ride.',
                        actionLabel: 'Retry',
                        onAction: () => setState(() => _ridesGeneration++),
                      )
                    else if (!snapshot.hasData)
                      const Padding(
                        padding: EdgeInsets.all(30),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else ...[
                      if (snapshot.connectionState == ConnectionState.waiting)
                        const LinearProgressIndicator(),
                      Text(
                        _destination == null
                            ? '${rides.length} available ${rides.length == 1 ? 'ride' : 'rides'}'
                            : '${rides.length} ${rides.length == 1 ? 'carpool' : 'carpools'} near your destination',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: context.khidma.primary,
                        ),
                      ),
                      if (_destination != null)
                        Padding(
                          padding: EdgeInsets.only(top: 6, bottom: 12),
                          child: Text(
                            'Drop-offs within 1 km. Check the exact meeting point in ride details.',
                            style: TextStyle(
                              color: context.khidma.mutedInk,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      if (rides.isEmpty)
                        KhidmaMenuCard(
                          child: Padding(
                            padding: const EdgeInsets.all(22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Icon(
                                  Icons.event_seat_outlined,
                                  size: 36,
                                  color: context.khidma.accent,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _destination == null
                                      ? 'No seats available right now.'
                                      : 'No matching seats right now.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Try another time window or book a private ride with the same destination.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: context.khidma.mutedInk,
                                    height: 1.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      for (final ride in rides)
                        CarpoolDiscoveryCard(
                          ride: ride,
                          dropoffDistanceKm: distances[ride.id],
                          onTap: () => widget.onRide != null
                              ? widget.onRide!(ride)
                              : Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        CarpoolRideDetailPage(rideId: ride.id),
                                  ),
                                ),
                        ),
                    ],
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _solo,
                      icon: const Icon(Icons.person_outline),
                      label: const Text('Prefer your own ride? Book a private ride'),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class CarpoolDiscoveryCard extends StatelessWidget {
  const CarpoolDiscoveryCard({
    super.key,
    required this.ride,
    required this.onTap,
    this.dropoffDistanceKm,
    this.onProfile,
  });
  final CarpoolRide ride;
  final VoidCallback onTap;
  final double? dropoffDistanceKm;
  final ValueChanged<String>? onProfile;
  @override
  Widget build(BuildContext context) {
    final time =
        '${MaterialLocalizations.of(context).formatMediumDate(ride.departureAt.toLocal())} · ${TimeOfDay.fromDateTime(ride.departureAt.toLocal()).format(context)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: KhidmaMenuCard(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (ride.driverReputation != null) ...[
                  RatedProfileName(
                    userId: ride.driverId,
                    role: 'driver',
                    reputation: ride.driverReputation,
                    onOpen: onProfile == null
                        ? null
                        : () => onProfile!(ride.driverId),
                  ),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      time,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: context.khidma.primary,
                      ),
                    ),
                    Text(
                      'RM ${ride.pricePerSeat.toStringAsFixed(2)} / seat',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: context.khidma.accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _stop(Icons.trip_origin, ride.pickupName),
                const SizedBox(height: 10),
                _stop(Icons.location_on_outlined, ride.destinationName),
                if (dropoffDistanceKm != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      '${(dropoffDistanceKm! * 1000).round()} m from your selected destination',
                      style: TextStyle(
                        color: context.khidma.mutedInk,
                        fontSize: 12,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${ride.seatsRemaining} ${ride.seatsRemaining == 1 ? 'seat' : 'seats'} left',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    TextButton.icon(
                      onPressed: onTap,
                      label: const Text('Review ride'),
                      icon: const Icon(Icons.arrow_forward, size: 17),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stop(IconData icon, String name) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 18, color: KhidmaColors.accent),
      const SizedBox(width: 10),
      Expanded(
        child: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    ],
  );
}
