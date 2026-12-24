import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/transport_booking.dart';
import '../models/carpool_ride.dart';
import '../models/delivery_request.dart';
import 'khidma_design.dart';
import 'app_overlay.dart';
import 'trip_ui.dart';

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
        (lat == 0 && lng == 0))
      return null;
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
    }.contains(r.status))
      return null;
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
}) async {
  Widget tile(BuildContext sheet, IconData icon, String name, String url) =>
      ListTile(
        leading: Icon(icon, color: sheet.khidma.primary),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.pop(sheet, Uri.parse(url)),
      );

  final uri = await showModalBottomSheet<Uri>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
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
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            tile(
              sheet,
              Icons.map_outlined,
              'Google Maps',
              'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
            ),
            tile(
              sheet,
              Icons.navigation_outlined,
              'Waze',
              'https://waze.com/ul?ll=$lat,$lng&navigate=yes',
            ),
            tile(
              sheet,
              Icons.apple,
              'Apple Maps',
              'https://maps.apple.com/?daddr=$lat,$lng&dirflg=d',
            ),
          ],
        ),
      ),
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

class JobNavigateButton extends StatelessWidget {
  const JobNavigateButton({super.key, required this.target});
  final JobNavigationTarget? target;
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

/// Peta kecil: pin pickup dan destination
class TripMiniMap extends StatelessWidget {
  const TripMiniMap({super.key, required this.booking});
  final TransportBooking booking;

  @override
  Widget build(BuildContext context) {
    final p = LatLng(booking.pickupLat, booking.pickupLng);
    final dLat = booking.destinationLat;
    final dLng = booking.destinationLng;
    final d = (dLat != null && dLng != null && !(dLat == 0 && dLng == 0))
        ? LatLng(dLat, dLng)
        : null;

    return ClipRRect(
      borderRadius: KhidmaLayout.cardRadius,
      child: SizedBox(
        height: 160,
        child: GoogleMap(
          style: context.khidma.mapStyle,
          initialCameraPosition: CameraPosition(target: p, zoom: 14),
          markers: {
            Marker(
              markerId: const MarkerId('p'),
              position: p,
              icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueAzure,
              ),
            ),
            if (d != null)
              Marker(
                markerId: const MarkerId('d'),
                position: d,
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueGreen,
                ),
              ),
          },
          polylines: d == null
              ? {}
              : {
                  Polyline(
                    polylineId: const PolylineId('line'),
                    points: [p, d],
                    color: kBlue,
                    width: 4,
                    patterns: [PatternItem.dash(18), PatternItem.gap(10)],
                  ),
                },
          onMapCreated: (c) async {
            if (d == null) return;
            await Future.delayed(const Duration(milliseconds: 300));
            try {
              await c.animateCamera(
                CameraUpdate.newLatLngBounds(
                  LatLngBounds(
                    southwest: LatLng(
                      p.latitude < d.latitude ? p.latitude : d.latitude,
                      p.longitude < d.longitude ? p.longitude : d.longitude,
                    ),
                    northeast: LatLng(
                      p.latitude > d.latitude ? p.latitude : d.latitude,
                      p.longitude > d.longitude ? p.longitude : d.longitude,
                    ),
                  ),
                  40,
                ),
              );
            } catch (_) {}
          },
          scrollGesturesEnabled: false,
          zoomGesturesEnabled: false,
          rotateGesturesEnabled: false,
          tiltGesturesEnabled: false,
          zoomControlsEnabled: false,
          myLocationButtonEnabled: false,
          mapToolbarEnabled: false,
          compassEnabled: false,
        ),
      ),
    );
  }
}
