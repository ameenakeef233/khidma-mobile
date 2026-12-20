import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/transport_booking.dart';
import 'khidma_design.dart';
import 'app_overlay.dart';
import 'trip_ui.dart';

Future<void> _open(BuildContext context, String url) async {
  final ok = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  );
  if (!ok && context.mounted) {
    AppOverlay.error('Unable to open maps', 'Tak dapat buka aplikasi peta.');
  }
}

Future<void> showNavigationChooser(
  BuildContext context, {
  required double lat,
  required double lng,
  required String label,
}) {
  Widget tile(IconData icon, String name, String url) => ListTile(
    leading: Icon(icon, color: context.khidma.primary),
    title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
    trailing: const Icon(Icons.chevron_right),
    onTap: () {
      Navigator.pop(context);
      _open(context, url);
    },
  );

  return showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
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
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            tile(
              Icons.map_outlined,
              'Google Maps',
              'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
            ),
            tile(
              Icons.navigation_outlined,
              'Waze',
              'https://waze.com/ul?ll=$lat,$lng&navigate=yes',
            ),
            tile(
              Icons.apple,
              'Apple Maps',
              'https://maps.apple.com/?daddr=$lat,$lng&dirflg=d',
            ),
          ],
        ),
      ),
    ),
  );
}

/// Butang navigate ikut status: accepted -> pickup, in_progress -> destination
class NavigateButton extends StatelessWidget {
  const NavigateButton({super.key, required this.booking});
  final TransportBooking booking;

  @override
  Widget build(BuildContext context) {
    final toPickup =
        booking.status == 'accepted' && booking.pickupPhase != 'picked_up';
    final lat = toPickup ? booking.pickupLat : booking.destinationLat;
    final lng = toPickup ? booking.pickupLng : booking.destinationLng;
    final name = toPickup ? booking.pickupName : booking.destinationName;
    if (lat == null || lng == null || (lat == 0 && lng == 0)) {
      return const SizedBox.shrink();
    }
    return FilledButton.tonalIcon(
      icon: const Icon(Icons.navigation_rounded),
      label: Text(toPickup ? 'Navigate to pickup' : 'Navigate to destination'),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
      onPressed: () =>
          showNavigationChooser(context, lat: lat, lng: lng, label: name),
    );
  }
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
