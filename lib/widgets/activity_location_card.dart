import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../models/selected_location.dart';
import 'activity_details.dart' show ActivitySection;
import 'khidma_design.dart';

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
  });
  final SelectedLocation? pickup, destination;
  final String? pickupName, destinationName;
  final String pickupLabel, destinationLabel, unavailableMessage;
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
                      child: _ActivityMap(
                        pickup: pickup,
                        destination: destination,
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
                                body: _ActivityMap(
                                  pickup: pickup,
                                  destination: destination,
                                  interactive: true,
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

class _ActivityMap extends StatefulWidget {
  const _ActivityMap({this.pickup, this.destination, this.interactive = false});
  final SelectedLocation? pickup, destination;
  final bool interactive;
  @override
  State<_ActivityMap> createState() => _ActivityMapState();
}

class _ActivityMapState extends State<_ActivityMap> {
  GoogleMapController? controller;
  List<LatLng> get points => [
    for (final p in [widget.pickup, widget.destination])
      if (p != null) LatLng(p.latitude, p.longitude),
  ];
  void fit() {
    if (controller == null || points.isEmpty) return;
    final a = points.first, b = points.last;
    if (a == b) {
      controller!.moveCamera(CameraUpdate.newLatLngZoom(a, 15));
      return;
    }
    controller!.moveCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(
            a.latitude < b.latitude ? a.latitude : b.latitude,
            a.longitude < b.longitude ? a.longitude : b.longitude,
          ),
          northeast: LatLng(
            a.latitude > b.latitude ? a.latitude : b.latitude,
            a.longitude > b.longitude ? a.longitude : b.longitude,
          ),
        ),
        44,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant _ActivityMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pickup != widget.pickup ||
        oldWidget.destination != widget.destination) {
      fit();
    }
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GoogleMap(
    initialCameraPosition: CameraPosition(target: points.first, zoom: 14),
    style: context.khidma.mapStyle,
    onMapCreated: (c) {
      controller = c;
      fit();
    },
    mapToolbarEnabled: false,
    myLocationButtonEnabled: false,
    zoomControlsEnabled: false,
    compassEnabled: widget.interactive,
    scrollGesturesEnabled: widget.interactive,
    zoomGesturesEnabled: widget.interactive,
    rotateGesturesEnabled: widget.interactive,
    tiltGesturesEnabled: false,
    markers: {
      if (widget.pickup != null)
        Marker(
          markerId: const MarkerId('pickup'),
          position: points.first,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueAzure,
          ),
          infoWindow: InfoWindow(title: widget.pickup!.name),
        ),
      if (widget.destination != null)
        Marker(
          markerId: const MarkerId('destination'),
          position: LatLng(
            widget.destination!.latitude,
            widget.destination!.longitude,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueOrange,
          ),
          infoWindow: InfoWindow(title: widget.destination!.name),
        ),
    },
  );
}
