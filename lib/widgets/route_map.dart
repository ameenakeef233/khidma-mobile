import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../main.dart';
import '../models/selected_location.dart';
import 'khidma_design.dart';

class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    this.pickup,
    this.destination,
    this.encodedPolyline,
    this.padding = EdgeInsets.zero,
  });

  final SelectedLocation? pickup;
  final SelectedLocation? destination;
  final String? encodedPolyline;
  final EdgeInsets padding;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  GoogleMapController? _controller;
  static const _campus = LatLng(3.0738, 101.4996);

  @override
  void didUpdateWidget(covariant RouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pickup != oldWidget.pickup ||
        widget.destination != oldWidget.destination) {
      _fitLocations();
    }
  }

  void _fitLocations() {
    final controller = _controller;
    if (controller == null || widget.pickup == null) {
      return;
    }
    final pickup = LatLng(widget.pickup!.latitude, widget.pickup!.longitude);
    final destination = widget.destination == null
        ? null
        : LatLng(widget.destination!.latitude, widget.destination!.longitude);
    if (destination == null) {
      controller.animateCamera(CameraUpdate.newLatLngZoom(pickup, 15));
      return;
    }
    controller.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(
            pickup.latitude < destination.latitude
                ? pickup.latitude
                : destination.latitude,
            pickup.longitude < destination.longitude
                ? pickup.longitude
                : destination.longitude,
          ),
          northeast: LatLng(
            pickup.latitude > destination.latitude
                ? pickup.latitude
                : destination.latitude,
            pickup.longitude > destination.longitude
                ? pickup.longitude
                : destination.longitude,
          ),
        ),
        64,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>{
      if (widget.pickup != null)
        Marker(
          markerId: const MarkerId('pickup'),
          position: LatLng(widget.pickup!.latitude, widget.pickup!.longitude),
          infoWindow: InfoWindow(title: widget.pickup!.name),
        ),
      if (widget.destination != null)
        Marker(
          markerId: const MarkerId('destination'),
          position: LatLng(
            widget.destination!.latitude,
            widget.destination!.longitude,
          ),
          infoWindow: InfoWindow(title: widget.destination!.name),
        ),
    };
    final points = _decodePolyline(widget.encodedPolyline ?? '');
    // #region agent log
    khidmaAgentLog(
      location: 'route_map.dart:build',
      message: 'google_map_widget_building',
      hypothesisId: 'H2',
      data: {
        'hasPickup': widget.pickup != null,
        'hasDestination': widget.destination != null,
        'polylineLength': widget.encodedPolyline?.length ?? 0,
      },
    );
    // #endregion
    return SizedBox(
      height: 230,
      child: ClipRRect(
        borderRadius: KhidmaLayout.cardRadius,
        child: GoogleMap(
          style: context.khidma.mapStyle,
          padding: widget.padding,
          initialCameraPosition: const CameraPosition(
            target: _campus,
            zoom: 14,
          ),
          onMapCreated: (controller) {
            // #region agent log
            khidmaAgentLog(
              location: 'route_map.dart:onMapCreated',
              message: 'google_map_created',
              hypothesisId: 'H5',
              data: const {'nativeViewCreated': true},
            );
            // #endregion
            _controller = controller;
            _fitLocations();
          },
          markers: markers,
          polylines: points.isEmpty
              ? {}
              : {
                  Polyline(
                    polylineId: const PolylineId('route'),
                    points: points,
                    color: context.khidma.primary,
                    width: 5,
                  ),
                },
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
        ),
      ),
    );
  }

  List<LatLng> _decodePolyline(String encoded) {
    final points = <LatLng>[];

    int index = 0;
    int lat = 0;
    int lng = 0;

    while (index < encoded.length) {
      int result = 0;
      int shift = 0;
      int byte;

      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20 && index < encoded.length);

      final deltaLat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

      lat += deltaLat;

      result = 0;
      shift = 0;

      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20 && index < encoded.length);

      final deltaLng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

      lng += deltaLng;

      points.add(LatLng(lat / 1e5, lng / 1e5));
    }

    return points;
  }
}
