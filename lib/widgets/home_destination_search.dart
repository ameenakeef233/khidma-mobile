import 'dart:async';

import 'package:flutter/material.dart';

import '../models/selected_location.dart';
import '../pages/carpool_page.dart';
import '../pages/transportpage.dart';
import '../services/destination_carpool_service.dart';
import '../services/places_service.dart';
import 'khidma_design.dart';
import 'location_autocomplete_field.dart';

enum DestinationRideChoice { carpool, solo }

class HomeDestinationSearch extends StatefulWidget {
  const HomeDestinationSearch({
    super.key,
    this.matchService,
    this.placesService,
    this.onSolo,
    this.onCarpool,
    this.compact = false,
    this.flat = false,
  });
  final DestinationCarpoolService? matchService;
  final PlacesService? placesService;
  final bool compact;
  final bool flat;
  final ValueChanged<SelectedLocation>? onSolo;
  final void Function(SelectedLocation, List<DestinationCarpoolMatch>)?
  onCarpool;
  @override
  State<HomeDestinationSearch> createState() => _HomeDestinationSearchState();
}

class _HomeDestinationSearchState extends State<HomeDestinationSearch> {
  late final _service = widget.matchService ?? DestinationCarpoolService();
  SelectedLocation? _destination;
  bool _checking = false;
  String? _error;
  int _generation = 0;
  void _openSolo(SelectedLocation place) {
    if (widget.onSolo != null) {
      widget.onSolo!(place);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TransportPage(initialDestination: place),
      ),
    );
  }

  Future<void> _select(SelectedLocation place) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final generation = ++_generation;
    setState(() {
      _destination = place;
      _checking = true;
      _error = null;
    });
    try {
      final matches = await _service
          .findMatches(place)
          .timeout(const Duration(seconds: 12));
      if (!mounted || generation != _generation) return;
      setState(() => _checking = false);
      if (matches.isEmpty) {
        _openSolo(place);
        return;
      }
      final choice = await showModalBottomSheet<DestinationRideChoice>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: context.khidma.background,
        builder: (_) =>
            DestinationRideSuggestions(destination: place, matches: matches),
      );
      if (!mounted || generation != _generation || choice == null) return;
      if (choice == DestinationRideChoice.solo) {
        _openSolo(place);
      } else if (widget.onCarpool != null) {
        widget.onCarpool!(place, matches);
      } else {
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => CarpoolPage(
              initialDestination: place,
              initialSuggestions: matches,
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _checking = false;
          _error =
              'Couldn’t check carpools. Retry or continue with a private ride.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.compact ? 'Where to?' : 'Where are we heading?',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w800,
              letterSpacing: -.6,
            ),
          ),
          if (!widget.compact || widget.flat) ...[
            const SizedBox(height: 6),
            Text(
              widget.flat ? 'Find a private ride or a carpool.' : 'Choose a destination. We’ll check for a carpool going your way.',
              style: TextStyle(color: context.khidma.mutedInk, height: 1.5),
            ),
          ],
          const SizedBox(height: 18),
          LocationAutocompleteField(
            label: 'Search a destination',
            showCurrentLocation: false,
            icon: Icons.search_rounded,
            selectedLocation: _destination,
            searchLatitude: 2.2213407,
            searchLongitude: 102.4531015,
            placesService: widget.placesService,
            onChanged: () {
              _generation++;
              setState(() {
                _destination = null;
                _checking = false;
                _error = null;
              });
            },
            onSelected: _select,
          ),
          if (_checking) ...[
            const SizedBox(height: 14),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text(
              'Looking for available seats nearby…',
              style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: context.khidma.mutedInk, height: 1.4),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => _select(_destination!),
                  child: const Text('Retry'),
                ),
                TextButton(
                  onPressed: () => _openSolo(_destination!),
                  child: const Text('Continue with private ride'),
                ),
              ],
            ),
          ] else if (_destination != null && !_checking)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextButton.icon(
                onPressed: () => _select(_destination!),
                icon: const Icon(Icons.route_outlined),
                label: const Text('Review ride options'),
              ),
            ),
        ],
      ),
    );
    if (widget.flat) {
      return Material(
        color: context.khidma.card,
        shape: RoundedRectangleBorder(
          borderRadius: KhidmaLayout.cardRadius,
          side: BorderSide(color: context.khidma.softGreen),
        ),
        clipBehavior: Clip.antiAlias,
        child: content,
      );
    }
    return KhidmaMenuCard(child: content);
  }
}

class DestinationRideSuggestions extends StatelessWidget {
  const DestinationRideSuggestions({
    super.key,
    required this.destination,
    required this.matches,
  });
  final SelectedLocation destination;
  final List<DestinationCarpoolMatch> matches;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .85,
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'A seat going your way',
            style: TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w800,
              letterSpacing: -.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            destination.name,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: context.khidma.accent,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${matches.length} ${matches.length == 1 ? 'carpool has' : 'carpools have'} seats within 1 km of your destination in the next 24 hours. Review pickup points before joining.',
            style: TextStyle(color: context.khidma.mutedInk, height: 1.5),
          ),
          const SizedBox(height: 20),
          for (final match in matches.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: KhidmaMenuCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${match.ride.pickupName} → ${match.ride.destinationName}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${MaterialLocalizations.of(context).formatMediumDate(match.ride.departureAt.toLocal())} · ${TimeOfDay.fromDateTime(match.ride.departureAt.toLocal()).format(context)}',
                        style: TextStyle(
                          color: context.khidma.mutedInk,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'RM ${match.ride.pricePerSeat.toStringAsFixed(2)} / seat · ${match.ride.seatsRemaining} left',
                        style: TextStyle(
                          color: context.khidma.accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () =>
                Navigator.pop(context, DestinationRideChoice.carpool),
            icon: const Icon(Icons.groups_outlined),
            label: const Text('View matching carpools'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, DestinationRideChoice.solo),
            child: const Text('Continue with private ride'),
          ),
          const SizedBox(height: 8),
          Text(
            'Nothing is booked until you confirm a ride.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
          ),
        ],
      ),
    ),
  );
}
