import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../models/popular_destination.dart';
import '../models/selected_location.dart';
import '../pages/carpool_ride_detail_page.dart';
import '../pages/finding_driver_page.dart';
import '../services/booking_service.dart';
import '../services/carpool_service.dart';
import '../services/fare_service.dart';
import '../services/places_service.dart';
import '../services/routes_service.dart';
import '../services/smart_match_service.dart';
import 'khidma_design.dart';
import 'app_overlay.dart';

class HighTrafficDestinationsSection extends StatefulWidget {
  const HighTrafficDestinationsSection({super.key});

  @override
  State<HighTrafficDestinationsSection> createState() =>
      _HighTrafficDestinationsSectionState();
}

class _HighTrafficDestinationsSectionState
    extends State<HighTrafficDestinationsSection> {
  final _smartMatchService = SmartMatchService();
  final _routesService = RoutesService();
  final _placesService = PlacesService();
  final _bookingService = BookingService();
  final _carpoolService = CarpoolService();
  late Future<List<PopularDestination>> _future;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _future = _smartMatchService.getPopularDestinations();
  }

  Future<void> _getMeThere(PopularDestination destination) async {
    setState(() => _isProcessing = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Location services OFF');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever ||
          permission == LocationPermission.denied) {
        throw Exception('Location permission ditolak');
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
        ),
      );

      final pickupAddress = await _placesService.reverseGeocode(
        position.latitude,
        position.longitude,
      );

      final pickup = SelectedLocation(
        placeId: 'current_location',
        name: pickupAddress,
        address: '',
        latitude: position.latitude,
        longitude: position.longitude,
      );
      final destinationLocation = SelectedLocation(
        placeId: 'popular_destination',
        name: destination.name,
        address: '',
        latitude: destination.lat,
        longitude: destination.lng,
      );

      final route = await _routesService.computeRoute(
        pickup: pickup,
        destination: destinationLocation,
      );
      final soloFare = FareService.estimate(route.distanceKm);
      final soloEtaMinutes =
          int.tryParse(
            route.duration?.replaceAll(RegExp(r'[^0-9]'), '') ?? '',
          ) ??
          15;

      final result = await _smartMatchService.findMatch(
        pickupLat: pickup.latitude,
        pickupLng: pickup.longitude,
        destinationLat: destination.lat,
        destinationLng: destination.lng,
        soloFare: soloFare,
        soloEtaMinutes: soloEtaMinutes,
      );

      if (!mounted) return;

      final choice = await _showConfirmationSheet(
        pickup: pickup,
        destinationName: destination.name,
        distanceKm: route.distanceKm,
        duration: route.duration,
        soloFare: soloFare,
        match: result.match,
        explanation: result.explanation,
      );

      if (choice == null) return; // user cancel

      if (choice == 'carpool' && result.match != null) {
        await _carpoolService.requestBooking(
          rideId: result.match!.rideId,
          seats: 1,
        );
        if (mounted) {
          await AppOverlay.success(
            'Request sent',
            'Your carpool booking request has been sent.',
          );
          if (!mounted) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  CarpoolRideDetailPage(rideId: result.match!.rideId),
            ),
          );
        }
      } else {
        final bookingId = await _bookingService.createBooking(
          pickupName: pickup.name,
          pickupLat: pickup.latitude,
          pickupLng: pickup.longitude,
          destinationName: destinationLocation.name,
          destinationLat: destinationLocation.latitude,
          destinationLng: destinationLocation.longitude,
          distanceKm: route.distanceKm,
          fare: soloFare,
          scheduledAt: DateTime.now(),
        );
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FindingDriverPage(bookingId: bookingId),
            ),
          );
        }
      }
    } on RoutesException catch (error) {
      if (mounted) AppOverlay.error('Could not calculate route', error.message);
    } on CarpoolException catch (error) {
      if (mounted) AppOverlay.error('Could not request carpool', error.message);
    } on BookingException catch (error) {
      if (mounted) AppOverlay.error('Could not create booking', error.message);
    } catch (error) {
      if (mounted) AppOverlay.error('Something went wrong', error.toString());
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<String?> _showConfirmationSheet({
    required SelectedLocation pickup,
    required String destinationName,
    required double distanceKm,
    required String? duration,
    required double soloFare,
    required dynamic match,
    required String? explanation,
  }) {
    String selectedMode = match != null ? 'carpool' : 'solo';

    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Confirm journey',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _DetailRow(
                      icon: Icons.my_location,
                      label: 'Pickup',
                      value: pickup.name,
                    ),
                    _DetailRow(
                      icon: Icons.location_on_outlined,
                      label: 'Destination',
                      value: destinationName,
                    ),
                    _DetailRow(
                      icon: Icons.route_outlined,
                      label: 'Distance',
                      value:
                          '${distanceKm.toStringAsFixed(1)} km'
                          '${duration != null ? ' · $duration' : ''}',
                    ),
                    const SizedBox(height: 16),
                    if (match != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.khidma.softGreen,
                          borderRadius: KhidmaLayout.smallRadius,
                        ),
                        child: Row(
                          children: [
                            const Text('🤖 ', style: TextStyle(fontSize: 18)),
                            Expanded(
                              child: Text(
                                explanation ??
                                    'A matching carpool is available.',
                                style: TextStyle(
                                  color: context.khidma.primary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: 'carpool',
                        groupValue: selectedMode,
                        onChanged: (value) =>
                            setSheetState(() => selectedMode = value!),
                        title: Text(
                          'Carpool — RM ${match.pricePerSeat.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'Share the ride and save on travel',
                        ),
                      ),
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: 'solo',
                        groupValue: selectedMode,
                        onChanged: (value) =>
                            setSheetState(() => selectedMode = value!),
                        title: Text(
                          'Private Ride — RM ${soloFare.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'Your own ride, ready when you are',
                        ),
                      ),
                    ] else ...[
                      _DetailRow(
                        icon: Icons.payments_outlined,
                        label: 'Fare',
                        value: 'RM ${soloFare.toStringAsFixed(2)} (Private Ride)',
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context, null),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: context.khidma.actionSurface,
                            ),
                            onPressed: () =>
                                Navigator.pop(context, selectedMode),
                            child: const Text('Confirm'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<PopularDestination>>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const SizedBox.shrink();
        }
        final destinations = snapshot.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Popular destinations',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: context.khidma.ink,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 120,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: destinations.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final destination = destinations[index];
                  return Container(
                    width: 160,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.khidma.card,
                      borderRadius: KhidmaLayout.cardRadius,
                      boxShadow: KhidmaLayout.cardShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          color: context.khidma.primary,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          destination.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const Spacer(),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              padding: EdgeInsets.zero,
                              backgroundColor: context.khidma.actionSurface,
                            ),
                            onPressed: _isProcessing
                                ? null
                                : () => _getMeThere(destination),
                            child: _isProcessing
                                ? SizedBox(
                                    height: 14,
                                    width: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: context.khidma.card,
                                    ),
                                  )
                                : const Text(
                                    'Get me there',
                                    style: TextStyle(fontSize: 11),
                                  ),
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

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: context.khidma.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.khidma.mutedInk,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
