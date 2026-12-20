import '../widgets/radar_photo.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../models/shared_resource.dart';
import '../services/campus_service.dart';
import '../widgets/campus_ui.dart';
import '../widgets/campus_radar_results.dart';
import '../widgets/khidma_design.dart';
import 'campus_resource_page.dart';

class CampusRadarPage extends StatefulWidget {
  const CampusRadarPage({
    super.key,
    this.publishResource,
    this.initialCenter,
    this.service,
    this.initialFilter = 'all',
    this.embedded = false,
  });
  final bool embedded;
  final CampusService? service;
  final String initialFilter;
  final LatLng? initialCenter;
  final SharedResource? publishResource;
  @override
  State<CampusRadarPage> createState() => _CampusRadarPageState();
}

class _CampusRadarPageState extends State<CampusRadarPage> {
  late final service = widget.service ?? CampusService();
  GoogleMapController? map;
  ScrollController? results;
  final sheet = DraggableScrollableController();
  late LatLng center =
      widget.initialCenter ?? const LatLng(2.2255074, 102.4551584);
  LatLng? position, point;
  List<Map<String, dynamic>> rows = [];
  late String filter = radarCategories.containsKey(widget.initialFilter)
      ? widget.initialFilter
      : 'all';
  String? selected, error;
  bool loading = true, locating = false, publishing = false;
  Timer? debounce;
  StreamSubscription<List<Map<String, dynamic>>>? changes;
  int generation = 0;
  final _photoMarkers = <String, BitmapDescriptor>{};
  final _loadingPhotos = <String>{};
  String? _markerKey(Map<String, dynamic> row) {
    final url = radarPhotoUrl(row);
    return url == null ? null : '${row['kind']}:$url';
  }

  void _loadPhotos(List<Map<String, dynamic>> points) {
    for (final row in points) {
      final key = _markerKey(row);
      if (key == null ||
          _photoMarkers.containsKey(key) ||
          !_loadingPhotos.add(key))
        continue;
      unawaited(
        radarPhotoMarker(
          radarPhotoUrl(row)!,
          driver: row['kind'] == 'carpool',
        ).then((icon) {
          _loadingPhotos.remove(key);
          if (mounted && icon != null)
            setState(() => _photoMarkers[key] = icon);
        }),
      );
    }
  }

  bool _initialAreaLoaded = false;
  static const cluster = ClusterManagerId('campus');
  List<Map<String, dynamic>> get visible =>
      rows
          .where(
            (r) =>
                radarCategories.containsKey(r['kind']) &&
                (filter == 'all' || r['kind'] == filter),
          )
          .toList()
        ..sort(
          (a, b) => a['id'] == b['id']
              ? 0
              : a['id'] == selected
              ? -1
              : b['id'] == selected
              ? 1
              : 0,
        );

  void _watch() {
    if (widget.publishResource != null) {
      setState(() => loading = false);
      return;
    }
    changes = service
        .watch(_query)
        .listen(
          (value) {
            if (mounted) {
              setState(() {
                rows = value;
                _loadPhotos(value);
                if (!rows.any((r) => r['id'] == selected)) selected = null;
                loading = false;
                error = null;
              });
            }
          },
          onError: (Object e) {
            if (mounted) {
              setState(() {
                rows = [];
                loading = false;
                error = e is CampusRadarSetupException
                    ? e.message
                    : 'Unable to load this area. Try again.';
              });
            }
          },
        );
  }

  Future<List<Map<String, dynamic>>> _query() async {
    final bounds = await map?.getVisibleRegion();
    if (bounds == null) return [];
    final version = generation;
    final overview = !_initialAreaLoaded && widget.initialCenter == null;
    final value = await service.radar(
      overview ? -90 : bounds.southwest.latitude,
      overview ? -180 : bounds.southwest.longitude,
      overview ? 90 : bounds.northeast.latitude,
      overview ? 180 : bounds.northeast.longitude,
    );
    if (overview && mounted) {
      _initialAreaLoaded = true;
      await _fitPins(value);
      return value;
    }
    return version == generation ? value : rows;
  }

  Future<void> _fitPins(List<Map<String, dynamic>> points) async {
    final shown = points
        .where((p) => filter == 'all' || p['kind'] == filter)
        .toList();
    if (shown.isEmpty || map == null) return;
    var south = 90.0, west = 180.0, north = -90.0, east = -180.0;
    for (final p in shown) {
      final lat = (p['lat'] as num).toDouble(),
          lng = (p['lng'] as num).toDouble();
      if (lat < south) south = lat;
      if (lat > north) north = lat;
      if (lng < west) west = lng;
      if (lng > east) east = lng;
    }
    if ((north - south).abs() < .0001 && (east - west).abs() < .0001) {
      await map!.animateCamera(
        CameraUpdate.newLatLngZoom(LatLng(south, west), 15),
      );
    } else {
      await map!.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(south, west),
            northeast: LatLng(north, east),
          ),
          48,
        ),
      );
    }
  }

  Future<void> _showAllPins() async {
    setState(() => loading = true);
    try {
      final value = await service.radar(-90, -180, 90, 180);
      if (!mounted) return;
      setState(() {
        rows = value;
        _loadPhotos(value);
        error = null;
        loading = false;
      });
      await _fitPins(value);
    } catch (_) {
      if (mounted)
        setState(() {
          loading = false;
          error = 'Unable to load pins. Try again.';
        });
    }
  }

  Future<void> _refresh() async {
    if (widget.publishResource != null) return;
    final version = ++generation;
    if (mounted) setState(() => loading = true);
    try {
      final value = await _query();
      if (mounted && version == generation) {
        setState(() {
          rows = value;
          _loadPhotos(value);
          error = null;
          loading = false;
        });
      }
    } catch (e) {
      if (mounted && version == generation) {
        setState(() {
          rows = [];
          loading = false;
          error = e is CampusRadarSetupException
              ? e.message
              : 'Unable to load this area. Try again.';
        });
      }
    }
  }

  void _idle() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 400), _refresh);
  }

  Future<void> _locate() async {
    if (locating) return;
    setState(() => locating = true);
    await campusRun('Finding your location…', () async {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw StateError('Location permission denied.');
      }
      final result = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      setState(() => position = LatLng(result.latitude, result.longitude));
      await map?.animateCamera(CameraUpdate.newLatLngZoom(position!, 14));
    });
    if (mounted) setState(() => locating = false);
  }

  Future<void> _publish() async {
    if (point == null || publishing) return;
    if (!await campusConfirm(
      context,
      'Publish this meeting point?',
      widget.publishResource?.kind == 'plan'
          ? 'This point is visible only to members of the plan Circle. Use a suitable meeting place.'
          : 'This point will be visible in public discovery. Choose a public meeting place, never a home address or someone else’s private location.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => publishing = true);
    await campusForm(
      context,
      widget.publishResource?.kind == 'plan'
          ? 'Circle meeting point'
          : 'Public meeting point',
      {
        'Place name': '',
        if (widget.publishResource?.kind == 'carpool') 'Public destination': '',
      },
      (v) async {
        final data = <String, dynamic>{
          'kind': widget.publishResource?.kind ?? 'location',
          'resource_id': widget.publishResource?.id,
          'title': v['Place name'],
          'lat': point!.latitude,
          'lng': point!.longitude,
          if (widget.publishResource?.kind == 'carpool')
            'public_destination': v['Public destination'],
        };
        final service = CampusService();
        if (const {
          'carpool',
          'listing',
        }.contains(widget.publishResource?.kind)) {
          await service.client.rpc(
            'campus_publish_radar_point',
            params: {'p_data': data},
          );
        } else {
          await service.action('publish_point', data);
        }
      },
    );
    if (mounted) {
      setState(() => publishing = false);
      await _refresh();
    }
  }

  @override
  void dispose() {
    debounce?.cancel();
    changes?.cancel();
    sheet.dispose();
    map?.dispose();
    super.dispose();
  }

  Future<void> _select(Map<String, dynamic> row, {bool open = false}) async {
    setState(() => selected = row['id']);
    if (results?.hasClients == true) results!.jumpTo(0);
    if (sheet.isAttached) {
      unawaited(
        sheet.animateTo(
          .55,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    }
    if (!open) return;
    if (row['resource_id'] == null) {
      await map?.animateCamera(
        CameraUpdate.newLatLng(
          LatLng(
            (row['lat'] as num).toDouble(),
            (row['lng'] as num).toDouble(),
          ),
        ),
      );
    } else {
      await openCampusResource(
        context,
        SharedResource(row['kind'], row['resource_id']),
      );
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.publishResource != null;
    final content = Stack(
      children: [
        GoogleMap(
          style: context.khidma.mapStyle,
          initialCameraPosition: CameraPosition(target: center, zoom: 14),
          padding: EdgeInsets.only(
            top: editing || widget.embedded ? 0 : 64,
            bottom: widget.embedded
                ? 0
                : MediaQuery.sizeOf(context).height * (editing ? .22 : .30),
          ),
          myLocationEnabled: position != null,
          myLocationButtonEnabled: false,
          onMapCreated: (controller) {
            map = controller;
            _watch();
          },
          onCameraMove: (p) {
            center = p.target;
            generation++;
          },
          onCameraIdle: _idle,
          onTap: editing ? (p) => setState(() => point = p) : null,
          clusterManagers: {
            ClusterManager(
              clusterManagerId: cluster,
              onClusterTap: (group) async {
                final zoom = await map?.getZoomLevel() ?? 14;
                await map?.animateCamera(
                  CameraUpdate.newLatLngZoom(
                    group.position,
                    (zoom + 2).clamp(0, 21),
                  ),
                );
              },
            ),
          },
          markers: {
            if (!editing)
              for (final row in visible)
                Marker(
                  markerId: MarkerId(row['id']),
                  clusterManagerId: cluster,
                  position: LatLng(
                    (row['lat'] as num).toDouble(),
                    (row['lng'] as num).toDouble(),
                  ),
                  icon:
                      _photoMarkers[_markerKey(row)] ??
                      BitmapDescriptor.defaultMarkerWithHue(
                        switch (row['kind']) {
                          'carpool' => BitmapDescriptor.hueGreen,
                          'listing' => BitmapDescriptor.hueAzure,
                          'solo' => BitmapDescriptor.hueViolet,
                          _ => BitmapDescriptor.hueOrange,
                        },
                      ),
                  infoWindow: InfoWindow(
                    title: row['title'],
                    snippet: row['kind'] == 'carpool'
                        ? 'Driver · ${(row['details'] as Map?)?['driver_name'] ?? 'Campus driver'}'
                        : radarCategories[row['kind']]!.label,
                  ),
                  onTap: () => _select(row),
                ),
            if (editing && point != null)
              Marker(
                markerId: const MarkerId('selected-point'),
                position: point!,
              ),
          },
        ),
        if (!editing)
          Positioned(
            right: widget.embedded ? 64 : 12,
            top: widget.embedded ? 12 : 64,
            child: Material(
              color: context.khidma.card,
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: 'Show all pins',
                onPressed: loading ? null : _showAllPins,
                icon: const Icon(Icons.zoom_out_map_rounded),
              ),
            ),
          ),
        if (!editing && !widget.embedded)
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final key in ['all', ...radarCategories.keys])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(
                          key == 'all' ? 'All' : radarCategories[key]!.label,
                        ),
                        avatar: key == 'all'
                            ? null
                            : Icon(
                                radarCategories[key]!.icon,
                                size: 18,
                                color: radarCategories[key]!.color,
                              ),
                        selected: filter == key,
                        showCheckmark: false,
                        backgroundColor: context.khidma.card,
                        onSelected: (_) => setState(() {
                          filter = key;
                          selected = null;
                        }),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (!editing && !widget.embedded)
          DraggableScrollableSheet(
            controller: sheet,
            initialChildSize: .36,
            minChildSize: .20,
            maxChildSize: .82,
            builder: (context, controller) {
              results = controller;
              return Material(
                elevation: 6,
                color: context.khidma.background,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
                clipBehavior: Clip.antiAlias,
                child: CampusRadarResults(
                  rows: visible,
                  category: filter,
                  controller: controller,
                  loading: loading,
                  error: error,
                  selected: selected,
                  onRefresh: _refresh,
                  onSelect: (row) => _select(row, open: true),
                ),
              );
            },
          ),
        if (editing)
          Align(
            alignment: Alignment.bottomCenter,
            child: Material(
              color: context.khidma.card,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      point == null
                          ? 'Tap the map to choose a meeting point.'
                          : widget.publishResource?.kind == 'plan'
                          ? 'Only members of this Circle can see this point.'
                          : 'Use a public meeting place. Never publish a private address.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: point == null || publishing ? null : _publish,
                      child: const Text('Publish meeting point'),
                    ),
                    TextButton(
                      onPressed: publishing
                          ? null
                          : () async {
                              if (await campusConfirm(
                                context,
                                'Remove this meeting point?',
                                'The original ride, listing or plan remains unchanged.',
                              )) {
                                await campusRun(
                                  'Removing point…',
                                  () => CampusService().action('remove_point', {
                                    'kind': widget.publishResource!.kind,
                                    'resource_id': widget.publishResource!.id,
                                  }),
                                );
                                await _refresh();
                              }
                            },
                      child: const Text('Remove published point'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (widget.embedded) ...[
          Positioned(
            top: 12,
            right: 12,
            child: IconButton.filled(
              tooltip: 'Open full map',
              style: IconButton.styleFrom(
                backgroundColor: context.khidma.card,
                foregroundColor: context.khidma.primary,
              ),
              icon: const Icon(Icons.fullscreen_rounded),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => CampusRadarPage(service: service),
                ),
              ),
            ),
          ),
          if (selected != null && visible.any((r) => r['id'] == selected))
            Positioned(
              bottom: 12,
              left: 12,
              right: 12,
              child: Material(
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: Builder(
                  builder: (context) {
                    final row = visible.firstWhere((r) => r['id'] == selected);
                    return ListTile(
                      leading: RadarPhoto(row: row, size: 44),
                      title: Text(
                        row['title'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: row['kind'] == 'carpool'
                          ? Text(
                              'Driver · ${(row['details'] as Map?)?['driver_name'] ?? 'Campus driver'}',
                            )
                          : null,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _select(row, open: true),
                    );
                  },
                ),
              ),
            ),
          if (loading)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(),
            ),
          if (error != null)
            Positioned(
              bottom: 12,
              left: 12,
              right: 12,
              child: Material(
                color: context.khidma.card,
                borderRadius: KhidmaLayout.smallRadius,
                child: ListTile(
                  title: Text(error!, style: campusCaption),
                  trailing: IconButton(
                    tooltip: 'Retry radar',
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(editing ? 'Meeting point' : 'Campus Live Radar'),
        actions: [
          IconButton(
            tooltip: 'Recenter',
            onPressed: locating ? null : _locate,
            icon: const Icon(Icons.my_location),
          ),
        ],
      ),
      body: SafeArea(child: content),
    );
  }
}
