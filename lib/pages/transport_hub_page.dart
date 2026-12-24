import '../widgets/page_refresh.dart';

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
import '../widgets/transport_popular_places.dart';
import '../widgets/transport_fare_estimate.dart';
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

  void _solo(
    BuildContext context, [
    SelectedLocation? destination,
    bool reviewOnReady = false,
  ]) {
    if (onSolo != null) {
      onSolo!(destination);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TransportPage(
          initialDestination: destination,
          reviewOnReady: reviewOnReady,
        ),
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
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            HomeDestinationSearch(
              compact: true,
              flat: true,
              placesService: placesService,
              matchService: matchService,
              onSolo: (place) => _solo(context, place),
            ),
            const SizedBox(height: KhidmaLayout.sectionGap),
            const Text('Choose a service', style: KhidmaLayout.sectionTitle),
            const SizedBox(height: 12),
            TransportServiceOptions(
              onSolo: () => _solo(context),
              onCarpool: () => _carpool(context),
              onDelivery: () => _delivery(context),
            ),
            CampusRecentPlaces(
              compact: true,
              transportStyle: true,
              onSelected: (place) => _solo(context, place, true),
            ),
            const SizedBox(height: KhidmaLayout.sectionGap),
            TransportDepartures(
              service: carpoolService,
              onBrowse: () => _carpool(context),
              onRide: (ride) => _ride(context, ride),
            ),
            TransportPopularPlaces(
              collapsible: true,
              onSelect: (place) => _solo(context, place, true),
            ),
            const SizedBox(height: KhidmaLayout.sectionGap),
            const TransportFareEstimate(collapsible: true),
            const SizedBox(height: KhidmaLayout.sectionGap),
            Material(
              color: context.khidma.card,
              shape: RoundedRectangleBorder(
                borderRadius: KhidmaLayout.cardRadius,
                side: BorderSide(color: context.khidma.softGreen),
              ),
              clipBehavior: Clip.antiAlias,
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
                      'My Activity',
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

/// Compact service choices with a readable row layout at enlarged text sizes.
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
      final stacked =
          MediaQuery.textScalerOf(context).scale(14) > 18 ||
          constraints.maxWidth < 290;
      final choices = [
        (
          key: 'solo',
          title: 'Private Ride',
          detail: 'A ride just for you',
          icon: Icons.directions_car_outlined,
          action: onSolo,
        ),
        (
          key: 'carpool',
          title: 'Carpool',
          detail: 'Share a ride & fare',
          icon: Icons.groups_outlined,
          action: onCarpool,
        ),
        (
          key: 'delivery',
          title: 'Delivery',
          detail: 'Food, items & parcels',
          icon: Icons.delivery_dining_outlined,
          action: onDelivery,
        ),
      ];
      Widget card(int index) {
        final choice = choices[index];
        final icon = Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: context.khidma.softGreen,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(choice.icon, size: 25, color: context.khidma.accent),
        );
        return Semantics(
          button: true,
          child: Material(
            key: ValueKey('transport-${choice.key}'),
            color: context.khidma.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: context.khidma.softGreen),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: choice.action,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: stacked
                    ? Row(
                        children: [
                          icon,
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  choice.title,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  choice.detail,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    color: context.khidma.mutedInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          icon,
                          const SizedBox(height: 12),
                          SizedBox(
                            height:
                                MediaQuery.textScalerOf(context).scale(14) *
                                2.6,
                            child: Text(
                              choice.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.3,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            height:
                                MediaQuery.textScalerOf(context).scale(11) *
                                2.8,
                            child: Text(
                              choice.detail,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.4,
                                color: context.khidma.mutedInk,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        );
      }

      if (stacked) {
        return Column(
          children: [
            for (var i = 0; i < choices.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: card(i)),
            ],
          ],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < choices.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: card(i)),
            ],
          ],
        ),
      );
    },
  );
}
