import '../widgets/page_refresh.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/carpool_ride.dart';
import '../models/selected_location.dart';
import '../services/app_mode_service.dart';
import '../services/booking_service.dart';
import '../services/carpool_service.dart';
import '../services/campus_service.dart';
import '../services/destination_carpool_service.dart';
import '../services/places_service.dart';
import '../widgets/app_mode_host.dart';
import '../widgets/campus_recent_places.dart';
import '../widgets/home_destination_search.dart';
import '../widgets/notifications_button.dart';
import '../widgets/khidma_design.dart';
import '../widgets/transport_departures.dart';
import 'campus_radar_page.dart';
import 'carpool_page.dart';
import 'carpool_ride_detail_page.dart';
import 'delivery_page.dart';
import 'my_activity_page.dart';
import 'transportpage.dart';

class TransportHubPage extends StatelessWidget {
  const TransportHubPage({
    super.key,
    this.bookingService,
    this.carpoolService,
    this.placesService,
    this.matchService,
    this.onSolo,
    this.onCarpool,
    this.onDelivery,
    this.onRide,
  });
  final BookingService? bookingService;
  final CarpoolService? carpoolService;
  final PlacesService? placesService;
  final DestinationCarpoolService? matchService;
  final ValueChanged<SelectedLocation?>? onSolo;
  final VoidCallback? onCarpool, onDelivery;
  final ValueChanged<CarpoolRide>? onRide;

  void _solo(BuildContext context, [SelectedLocation? destination]) {
    if (onSolo != null) {
      onSolo!(destination);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TransportPage(initialDestination: destination),
      ),
    );
  }

  void _carpool(BuildContext context) {
    if (onCarpool != null) {
      onCarpool!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CarpoolPage(
          bookingService: bookingService,
          carpoolService: carpoolService,
        ),
      ),
    );
  }

  void _delivery(BuildContext context) {
    if (onDelivery != null) {
      onDelivery!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const DeliveryPage()),
    );
  }

  void _ride(BuildContext context, CarpoolRide ride) {
    if (onRide != null) {
      onRide!(ride);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CarpoolRideDetailPage(rideId: ride.id),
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
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Transport'),
        actions: const [NotificationsButton()],
      ),
      // Each ride screen enforces the existing active-journey guard. Browsing
      // this shared hub must also leave Delivery accessible during a ride.
      body: PageRefresh(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            TransportServiceOptions(
              onSolo: () => _solo(context),
              onCarpool: () => _carpool(context),
              onDelivery: () => _delivery(context),
            ),
            const SizedBox(height: 28),
            const Text(
              'Plan your next journey',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                letterSpacing: -.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Find a ride to the place you have in mind.',
              style: TextStyle(color: context.khidma.mutedInk, height: 1.5),
            ),
            const SizedBox(height: 14),
            HomeDestinationSearch(
              compact: true,
              placesService: placesService,
              matchService: matchService,
              onSolo: (place) => _solo(context, place),
            ),
            CampusRecentPlaces(
              compact: true,
              onSelected: (place) => _solo(context, place),
            ),
            const SizedBox(height: 28),
            TransportDepartures(
              service: carpoolService,
              onBrowse: () => _carpool(context),
              onRide: (ride) => _ride(context, ride),
            ),
            const SizedBox(height: 22),
            KhidmaMenuCard(
              child: Column(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    leading: Icon(
                      Icons.receipt_long_outlined,
                      color: context.khidma.accent,
                    ),
                    title: const Text(
                      'Your activity',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Rides, deliveries and booking history',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const MyActivityPage(),
                      ),
                    ),
                  ),
                  if (CampusService.enabled) ...[
                    const Divider(height: 1, indent: 18, endIndent: 18),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
                      leading: Icon(
                        Icons.radar_rounded,
                        color: context.khidma.accent,
                      ),
                      title: const Text(
                        'Campus Live Radar',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'Explore what’s around you on the map',
                      ),
                      trailing: const Icon(Icons.north_east, size: 20),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const CampusRadarPage(),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Equal-sized choices in one section, with the same interaction and hierarchy.
class TransportServiceOptions extends StatelessWidget {
  const TransportServiceOptions({
    super.key,
    required this.onSolo,
    required this.onCarpool,
    required this.onDelivery,
  });
  final VoidCallback onSolo, onCarpool, onDelivery;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final textScale = MediaQuery.textScalerOf(context).scale(14);
      final wide = constraints.maxWidth >= 760 && textScale <= 20;
      final cards = [
        _TransportOptionCard(
          key: const ValueKey('transport-solo'),
          title: 'Solo ride',
          description: 'Your ride, your schedule.',
          icon: Icons.directions_car_rounded,
          tint: const Color(0xFFF6E8DD),
          accent: const Color(0xFF9B4A2D),
          minHeight: 126.0 + math.max(0.0, textScale - 14) * 10,
          onTap: onSolo,
        ),
        _TransportOptionCard(
          key: const ValueKey('transport-carpool'),
          title: 'Carpool',
          description: 'Share a ride and the fare.',
          icon: Icons.groups_rounded,
          tint: const Color(0xFFEAF0E3),
          accent: const Color(0xFF527344),
          minHeight: 126.0 + math.max(0.0, textScale - 14) * 10,
          onTap: onCarpool,
        ),
        _TransportOptionCard(
          key: const ValueKey('transport-delivery'),
          title: 'Delivery',
          description: 'Food, essentials and parcels.',
          icon: Icons.delivery_dining_rounded,
          tint: const Color(0xFFE7EDF5),
          accent: const Color(0xFF476A91),
          minHeight: 126.0 + math.max(0.0, textScale - 14) * 10,
          onTap: onDelivery,
        ),
      ];
      if (wide) {
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, card) in cards.indexed) ...[
                if (index > 0) const SizedBox(width: 14),
                Expanded(child: card),
              ],
            ],
          ),
        );
      }
      return Column(
        children: [
          for (final (index, card) in cards.indexed) ...[
            if (index > 0) const SizedBox(height: 12),
            card,
          ],
        ],
      );
    },
  );
}

class _TransportOptionCard extends StatelessWidget {
  const _TransportOptionCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.tint,
    required this.accent,
    required this.minHeight,
    required this.onTap,
  });
  final String title, description;
  final IconData icon;
  final Color tint, accent;
  final double minHeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    return Semantics(
      button: true,
      child: Container(
        decoration: BoxDecoration(
          color: context.khidma.card,
          borderRadius: BorderRadius.circular(23),
          border: Border.all(color: const Color(0xFFEADFD7)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x073B2A22),
              blurRadius: 16,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(23),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Padding(
                padding: const EdgeInsets.all(17),
                child: Row(
                  children: [
                    Container(
                      width: 60,
                      height: 68,
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(19),
                      ),
                      child: Icon(icon, size: 34, color: accent),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            description,
                            style: TextStyle(
                              fontSize: 12,
                              color: context.khidma.mutedInk,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!largeText) ...[
                      const SizedBox(width: 10),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 19,
                        color: accent,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
