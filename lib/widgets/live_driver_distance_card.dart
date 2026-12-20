import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/selected_location.dart';
import '../services/driver_status_service.dart';
import '../services/routes_service.dart';
import 'khidma_design.dart';

class LiveDriverDistanceCard extends StatefulWidget {
  const LiveDriverDistanceCard({
    super.key,
    required this.driverId,
    required this.targetLat,
    required this.targetLng,
  });

  final String driverId;
  final double targetLat;
  final double targetLng;

  @override
  State<LiveDriverDistanceCard> createState() => _LiveDriverDistanceCardState();
}

class _LiveDriverDistanceCardState extends State<LiveDriverDistanceCard> {
  final _routes = RoutesService();
  StreamSubscription<Map<String, double>?>? _sub;
  Timer? _timer;

  double? _lat;
  double? _lng;

  // hasil jalan sebenar
  double? _roadKm;
  int? _etaMin;

  // untuk had panggilan API
  double? _fetchedLat;
  double? _fetchedLng;
  DateTime? _fetchedAt;
  bool _fetching = false;
  int _generation = 0;

  // jarak terjauh yang pernah dilihat = baseline bar
  double _baselineKm = 0;

  @override
  void initState() {
    super.initState();
    _subscribe();
    _timer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _maybeFetchRoute(),
    );
  }

  void _clearLocation() {
    if (!mounted) return;
    setState(() {
      _generation++;
      _lat = null;
      _lng = null;
      _resetRoute();
    });
  }

  void _resetRoute() {
    _roadKm = null;
    _etaMin = null;
    _fetchedLat = null;
    _fetchedLng = null;
    _fetchedAt = null;
    _baselineKm = 0;
  }

  void _subscribe() {
    _sub = DriverStatusService()
        .watchDriverLocation(widget.driverId)
        .listen(
          (loc) {
            if (!mounted) return;
            if (loc == null) {
              _clearLocation();
              return;
            }
            setState(() {
              _lat = loc['lat'];
              _lng = loc['lng'];
            });
            _maybeFetchRoute();
          },
          onError: (Object error) => _clearLocation(),
          onDone: _clearLocation,
        );
  }

  @override
  void didUpdateWidget(covariant LiveDriverDistanceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.driverId != widget.driverId) {
      _sub?.cancel();
      _clearLocation();
      _subscribe();
    } else if (oldWidget.targetLat != widget.targetLat ||
        oldWidget.targetLng != widget.targetLng) {
      _generation++;
      _resetRoute();
      _maybeFetchRoute();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  double _straightKm(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180;
    final dLng = (lng2 - lng1) * math.pi / 180;
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180) *
            math.cos(lat2 * math.pi / 180) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  /// "300s" -> 5 min. "5 mins" -> 5. Selain itu null.
  int? _parseMinutes(String? d) {
    if (d == null || d.isEmpty) return null;
    final sec = RegExp(r'^(\d+(?:\.\d+)?)s$').firstMatch(d.trim());
    if (sec != null) {
      return (double.parse(sec.group(1)!) / 60).ceil().clamp(1, 999);
    }
    final lower = d.toLowerCase();
    final n = RegExp(r'\d+').firstMatch(lower);
    if (n != null && lower.contains('min')) {
      return int.parse(n.group(0)!).clamp(1, 999);
    }
    return null;
  }

  Future<void> _maybeFetchRoute() async {
    final lat = _lat;
    final lng = _lng;
    if (lat == null || lng == null || _fetching) return;

    if (_fetchedLat != null && _fetchedAt != null) {
      final moved =
          _straightKm(_fetchedLat!, _fetchedLng!, lat, lng) * 1000; // meter
      final age = DateTime.now().difference(_fetchedAt!).inSeconds;
      if (moved < 40 || age < 15) return;
    }

    _fetching = true;
    final generation = _generation;
    try {
      final result = await _routes.computeRoute(
        pickup: SelectedLocation(
          placeId: 'driver_live',
          name: 'Driver',
          address: '',
          latitude: lat,
          longitude: lng,
        ),
        destination: SelectedLocation(
          placeId: 'pickup_target',
          name: 'Pickup',
          address: '',
          latitude: widget.targetLat,
          longitude: widget.targetLng,
        ),
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _roadKm = result.distanceKm;
        _etaMin = _parseMinutes(result.duration);
        _fetchedLat = lat;
        _fetchedLng = lng;
        _fetchedAt = DateTime.now();
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _roadKm = null;
        _etaMin = null;
      });
    } finally {
      _fetching = false;
      if (mounted && generation != _generation) _maybeFetchRoute();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_lat == null || _lng == null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.khidma.card,
          borderRadius: KhidmaLayout.smallRadius,
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Text(
              'Waiting for driver location...',
              style: TextStyle(color: context.khidma.mutedInk),
            ),
          ],
        ),
      );
    }

    final straight = _straightKm(
      _lat!,
      _lng!,
      widget.targetLat,
      widget.targetLng,
    );
    final distance = _roadKm ?? straight;
    final eta = _etaMin ?? math.max(1, (distance / 25 * 60).ceil());
    final arrived = distance < 0.1;

    if (distance > _baselineKm) _baselineKm = distance;
    final base = math.max(_baselineKm, 0.3);
    final progress = arrived ? 1.0 : (1 - distance / base).clamp(0.0, 1.0);

    final distText = distance < 1
        ? '${(distance * 1000).round()} m'
        : '${distance.toStringAsFixed(1)} km';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: context.khidma.softGreen,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: arrived
                      ? Text(
                          'Driver Arrived',
                          key: const ValueKey('arrived'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: context.khidma.primary,
                          ),
                        )
                      : Row(
                          key: const ValueKey('eta'),
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '$eta',
                              style: TextStyle(
                                fontSize: 32,
                                height: 1,
                                fontWeight: FontWeight.w900,
                                color: context.khidma.primary,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text(
                                'min more',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: context.khidma.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              if (!arrived)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: context.khidma.card,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    distText,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: context.khidma.ink,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, c) {
              const icon = 30.0;
              final track = c.maxWidth - icon;
              final carLeft = (progress * track).clamp(0.0, track);
              return SizedBox(
                height: icon,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: icon / 2),
                      decoration: BoxDecoration(
                        color: context.khidma.card,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOut,
                      height: 6,
                      width: carLeft + icon / 2,
                      margin: const EdgeInsets.only(left: icon / 2),
                      decoration: BoxDecoration(
                        color: context.khidma.actionSurface,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOut,
                      left: carLeft,
                      child: Container(
                        width: icon,
                        height: icon,
                        decoration: BoxDecoration(
                          color: context.khidma.actionSurface,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: context.khidma.card,
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.directions_car_filled_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      child: Icon(
                        Icons.person_pin_circle_rounded,
                        size: icon,
                        color: arrived
                            ? context.khidma.primary
                            : context.khidma.mutedInk,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
