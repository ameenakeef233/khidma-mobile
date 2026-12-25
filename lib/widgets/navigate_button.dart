import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/transport_booking.dart';
import '../models/carpool_ride.dart';
import '../models/delivery_request.dart';
import '../services/job_navigation_service.dart';
import 'khidma_design.dart';
import 'app_overlay.dart';
import 'activity_location_card.dart' show activityLocation;
import 'route_map.dart';

/// The next physical stop for an assigned, unfinished job.
class JobNavigationTarget {
  const JobNavigationTarget({
    required this.lat,
    required this.lng,
    required this.name,
    required this.toPickup,
  });
  final double lat, lng;
  final String name;
  final bool toPickup;
  String get buttonLabel =>
      toPickup ? 'Navigate to pickup' : 'Navigate to destination';

  static JobNavigationTarget? _stop(
    bool pickup,
    double? lat,
    double? lng,
    String name,
  ) {
    if (lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180 ||
        (lat == 0 && lng == 0)) {
      return null;
    }
    return JobNavigationTarget(
      lat: lat,
      lng: lng,
      name: name,
      toPickup: pickup,
    );
  }

  static JobNavigationTarget? transport(TransportBooking b) {
    if (!{'accepted', 'in_progress'}.contains(b.status)) return null;
    final pickup = b.status == 'accepted' && b.pickupPhase != 'picked_up';
    return _stop(
      pickup,
      pickup ? b.pickupLat : b.destinationLat,
      pickup ? b.pickupLng : b.destinationLng,
      pickup ? b.pickupName : b.destinationName,
    );
  }

  static JobNavigationTarget? delivery(DeliveryRequest r) {
    if (!{
      'accepted',
      'awaiting_approval',
      'purchased',
      'in_progress',
    }.contains(r.status)) {
      return null;
    }
    final pickup = r.status == 'accepted' || r.status == 'awaiting_approval';
    return _stop(
      pickup,
      pickup ? r.pickupLat : r.destinationLat,
      pickup ? r.pickupLng : r.destinationLng,
      pickup ? r.pickupName : r.destinationName,
    );
  }

  static JobNavigationTarget? carpool(CarpoolRide r) {
    if (!r.isPreStart && r.status != 'in_progress') return null;
    return _stop(
      r.isPreStart,
      r.isPreStart ? r.pickupLat : r.destinationLat,
      r.isPreStart ? r.pickupLng : r.destinationLng,
      r.isPreStart ? r.pickupName : r.destinationName,
    );
  }
}

Future<void> showNavigationChooser(
  BuildContext context, {
  required double lat,
  required double lng,
  required String label,
  JobNavigationService? navigation,
}) async {
  final uri = await showModalBottomSheet<Uri>(
    context: context,
    showDragHandle: true,
    builder: (_) => _NavigationChooser(
      lat: lat,
      lng: lng,
      label: label,
      navigation: navigation ?? JobNavigationService.shared,
    ),
  );
  if (uri == null || !context.mounted) return;
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // Platform launch errors use the same recoverable feedback as a false result.
  }
  if (context.mounted) {
    AppOverlay.error(
      'Unable to open maps',
      'Try another maps app or check that it is available on your phone.',
    );
  }
}

class _NavigationChooser extends StatefulWidget {
  const _NavigationChooser({
    required this.lat,
    required this.lng,
    required this.label,
    required this.navigation,
  });

  final double lat, lng;
  final String label;
  final JobNavigationService navigation;

  @override
  State<_NavigationChooser> createState() => _NavigationChooserState();
}

class _NavigationChooserState extends State<_NavigationChooser> {
  bool _openingGoogle = false;

  Future<void> _openGoogle() async {
    if (_openingGoogle) return;
    setState(() => _openingGoogle = true);
    final uri = await widget.navigation.googleMaps(
      lat: widget.lat,
      lng: widget.lng,
      label: widget.label,
    );
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context, uri);
    }
  }

  Widget _tile(IconData icon, String name, VoidCallback onTap) => ListTile(
    leading: Icon(icon, color: context.khidma.primary),
    title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
    enabled: !_openingGoogle,
    trailing: _openingGoogle && name == 'Google Maps'
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.chevron_right),
    onTap: _openingGoogle ? null : onTap,
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _tile(Icons.map_outlined, 'Google Maps', _openGoogle),
          _tile(
            Icons.navigation_outlined,
            'Waze',
            () => Navigator.pop(
              context,
              Uri.https('waze.com', '/ul', {
                'll': '${widget.lat},${widget.lng}',
                'navigate': 'yes',
              }),
            ),
          ),
          _tile(
            Icons.apple,
            'Apple Maps',
            () => Navigator.pop(
              context,
              Uri.https('maps.apple.com', '/', {
                'daddr': '${widget.lat},${widget.lng}',
                'dirflg': 'd',
              }),
            ),
          ),
        ],
      ),
    ),
  );
}

class JobNavigateButton extends StatelessWidget {
  const JobNavigateButton({super.key, required this.target, this.navigation});
  final JobNavigationTarget? target;
  final JobNavigationService? navigation;
  @override
  Widget build(BuildContext context) {
    final stop = target;
    if (stop == null) return const SizedBox.shrink();
    return FilledButton.tonalIcon(
      icon: const Icon(Icons.navigation_rounded),
      label: Text(stop.buttonLabel),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
      onPressed: () => showNavigationChooser(
        context,
        lat: stop.lat,
        lng: stop.lng,
        label: stop.name,
        navigation: navigation,
      ),
    );
  }
}

/// Existing transport entry points share the same status-aware navigation.
class NavigateButton extends StatelessWidget {
  const NavigateButton({super.key, required this.booking});
  final TransportBooking booking;
  @override
  Widget build(BuildContext context) =>
      JobNavigateButton(target: JobNavigationTarget.transport(booking));
}

/// Compact road-route preview for existing transport entry points.
class TripMiniMap extends StatelessWidget {
  const TripMiniMap({super.key, required this.booking});
  final TransportBooking booking;

  @override
  Widget build(BuildContext context) => RouteMap(
    height: 160,
    interactive: false,
    pickup: activityLocation(
      booking.pickupName,
      booking.pickupLat,
      booking.pickupLng,
    ),
    destination: activityLocation(
      booking.destinationName,
      booking.destinationLat,
      booking.destinationLng,
    ),
  );
}
