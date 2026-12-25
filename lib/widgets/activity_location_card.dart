import 'package:flutter/material.dart';

import '../models/selected_location.dart';
import '../services/route_preview_service.dart';
import 'activity_details.dart' show ActivitySection;
import 'khidma_design.dart';
import 'route_map.dart';

SelectedLocation? activityLocation(String name, double? lat, double? lng) =>
    lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180 ||
        (lat == 0 && lng == 0)
    ? null
    : SelectedLocation(
        placeId: '',
        name: name,
        address: name,
        latitude: lat,
        longitude: lng,
      );

class ActivityLocationCard extends StatelessWidget {
  const ActivityLocationCard({
    super.key,
    this.pickup,
    this.destination,
    this.pickupName,
    this.destinationName,
    this.pickupLabel = 'Pickup',
    this.destinationLabel = 'Destination',
    this.unavailableMessage = 'No location was recorded for this activity.',
    this.previewService,
  });
  final SelectedLocation? pickup, destination;
  final String? pickupName, destinationName;
  final String pickupLabel, destinationLabel, unavailableMessage;
  final RoutePreviewService? previewService;
  @override
  Widget build(BuildContext context) => ActivitySection(
    title: 'Location',
    icon: Icons.map_outlined,
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: pickup == null && destination == null ? null : 200,
          child: pickup == null && destination == null
              ? Container(
                  constraints: const BoxConstraints(minHeight: 200),
                  color: context.khidma.softGreen,
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.location_off_outlined,
                        color: context.khidma.mutedInk,
                        size: 30,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        unavailableMessage,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.khidma.mutedInk,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                )
              : Stack(
                  children: [
                    Positioned.fill(
                      child: RouteMap(
                        pickup: pickup,
                        destination: destination,
                        height: null,
                        interactive: false,
                        borderRadius: BorderRadius.zero,
                        previewService: previewService,
                      ),
                    ),
                    Positioned(
                      right: 12,
                      top: 12,
                      child: Material(
                        color: context.khidma.card,
                        borderRadius: BorderRadius.circular(12),
                        child: IconButton(
                          tooltip: 'Expand map',
                          icon: const Icon(
                            Icons.open_in_full_rounded,
                            size: 20,
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => Scaffold(
                                appBar: AppBar(
                                  centerTitle: true,
                                  title: const Text('Location'),
                                ),
                                body: RouteMap(
                                  pickup: pickup,
                                  destination: destination,
                                  height: null,
                                  interactive: true,
                                  borderRadius: BorderRadius.zero,
                                  previewService: previewService,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        if (pickup != null ||
            destination != null ||
            pickupName?.isNotEmpty == true ||
            destinationName?.isNotEmpty == true)
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                if (pickup != null || pickupName?.isNotEmpty == true)
                  _Place(
                    label: pickupLabel,
                    name: pickup?.name ?? pickupName!,
                    color: const Color(0xFF247BA0),
                  ),
                if ((pickup != null || pickupName?.isNotEmpty == true) &&
                    (destination != null ||
                        destinationName?.isNotEmpty == true))
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1),
                  ),
                if (destination != null || destinationName?.isNotEmpty == true)
                  _Place(
                    label: destinationLabel,
                    name: destination?.name ?? destinationName!,
                    color: const Color(0xFFA0472B),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _Place extends StatelessWidget {
  const _Place({required this.label, required this.name, required this.color});
  final String label, name;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Icon(Icons.circle, size: 10, color: color),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 12, color: context.khidma.mutedInk),
            ),
            const SizedBox(height: 3),
            Text(
              name,
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: context.khidma.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
