import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../models/selected_location.dart';
import '../services/route_preview_service.dart';
import 'khidma_design.dart';

class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    this.pickup,
    this.destination,
    this.encodedPolyline,
    this.padding = EdgeInsets.zero,
    this.height = 230,
    this.interactive = true,
    this.borderRadius = KhidmaLayout.cardRadius,
    this.previewService,
  });

  final SelectedLocation? pickup, destination;
  final String? encodedPolyline;
  final EdgeInsets padding;
  final double? height;
  final bool interactive;
  final BorderRadius borderRadius;
  final RoutePreviewService? previewService;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  GoogleMapController? _controller;
  List<LatLng> _route = [];
  bool _loading = false, _failed = false;
  int _generation = 0;

  List<LatLng> get _stops => [
    for (final location in [widget.pickup, widget.destination])
      if (location != null) LatLng(location.latitude, location.longitude),
  ];

  String _key(RouteMap map) =>
      '${map.pickup?.latitude},${map.pickup?.longitude}|'
      '${map.destination?.latitude},${map.destination?.longitude}';

  @override
  void initState() {
    super.initState();
    _loadRoute();
  }

  @override
  void didUpdateWidget(covariant RouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_key(oldWidget) != _key(widget) ||
        oldWidget.encodedPolyline != widget.encodedPolyline ||
        oldWidget.previewService != widget.previewService) {
      _loadRoute();
    }
  }

  Future<void> _loadRoute() async {
    final generation = ++_generation;
    final pickup = widget.pickup, destination = widget.destination;
    final supplied = decodeRoutePolyline(widget.encodedPolyline ?? '');
    final needsRoute =
        pickup != null &&
        destination != null &&
        (pickup.latitude != destination.latitude ||
            pickup.longitude != destination.longitude);
    setState(() {
      _route = needsRoute && supplied.length >= 2 ? supplied : [];
      _loading = needsRoute && _route.isEmpty;
      _failed = false;
    });
    _scheduleFit();
    if (!_loading) return;
    try {
      final points = await (widget.previewService ?? RoutePreviewService.shared)
          .load(pickup: pickup!, destination: destination!);
      if (!mounted || generation != _generation) return;
      setState(() {
        _route = points;
        _loading = false;
      });
      _scheduleFit();
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _scheduleFit() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fitLocations();
    });
  }

  Future<void> _fitLocations() async {
    final controller = _controller;
    final points = [..._stops, ..._route];
    if (controller == null || points.isEmpty) return;
    var south = points.first.latitude, north = south;
    var west = points.first.longitude, east = west;
    for (final point in points.skip(1)) {
      if (point.latitude < south) south = point.latitude;
      if (point.latitude > north) north = point.latitude;
      if (point.longitude < west) west = point.longitude;
      if (point.longitude > east) east = point.longitude;
    }
    try {
      if (south == north && west == east) {
        await controller.moveCamera(
          CameraUpdate.newLatLngZoom(points.first, 15),
        );
      } else {
        await controller.moveCamera(
          CameraUpdate.newLatLngBounds(
            LatLngBounds(
              southwest: LatLng(south, west),
              northeast: LatLng(north, east),
            ),
            44,
          ),
        );
      }
    } catch (_) {
      // A platform map can be disposed while an async route is completing.
    }
  }

  @override
  void dispose() {
    _generation++;
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.height,
    child: ClipRRect(
      borderRadius: widget.borderRadius,
      child: Stack(
        children: [
          Positioned.fill(
            child: GoogleMap(
              style: context.khidma.mapStyle,
              padding: widget.padding,
              initialCameraPosition: CameraPosition(
                target:
                    _stops.firstOrNull ?? const LatLng(2.2213407, 102.4531015),
                zoom: 14,
              ),
              onMapCreated: (controller) {
                _controller = controller;
                _scheduleFit();
              },
              markers: {
                if (widget.pickup != null)
                  Marker(
                    markerId: const MarkerId('pickup'),
                    position: LatLng(
                      widget.pickup!.latitude,
                      widget.pickup!.longitude,
                    ),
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
              polylines: {
                if (_route.length >= 2)
                  Polyline(
                    polylineId: const PolylineId('route'),
                    points: _route,
                    color: const Color(0xFF247BA0),
                    width: 5,
                    startCap: Cap.roundCap,
                    endCap: Cap.roundCap,
                    jointType: JointType.round,
                  ),
              },
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              mapToolbarEnabled: false,
              compassEnabled: widget.interactive,
              scrollGesturesEnabled: widget.interactive,
              zoomGesturesEnabled: widget.interactive,
              rotateGesturesEnabled: widget.interactive,
              tiltGesturesEnabled: false,
            ),
          ),
          if (_loading || _failed)
            Positioned(
              left: 12,
              right: 60,
              top: 12,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Material(
                  color: context.khidma.card,
                  borderRadius: BorderRadius.circular(12),
                  elevation: 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_loading)
                          const SizedBox.square(
                            dimension: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          Icon(
                            Icons.alt_route_rounded,
                            size: 16,
                            color: context.khidma.mutedInk,
                          ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _loading ? 'Loading route…' : 'Route unavailable',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        if (_failed) ...[
                          const SizedBox(width: 4),
                          TextButton(
                            onPressed: _loadRoute,
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              minimumSize: const Size(40, 32),
                            ),
                            child: const Text('Retry'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
