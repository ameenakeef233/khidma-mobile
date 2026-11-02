import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../services/driver_status_service.dart';

class DriverLocationBroadcaster extends StatefulWidget {
  const DriverLocationBroadcaster({super.key, required this.child});

  final Widget child;

  @override
  State<DriverLocationBroadcaster> createState() =>
      _DriverLocationBroadcasterState();
}

class _DriverLocationBroadcasterState
    extends State<DriverLocationBroadcaster> {
  final _driverStatusService = DriverStatusService();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _pushLocation();
    _timer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _pushLocation(),
    );
  }

  Future<void> _pushLocation() async {
    try {
      final position = await Geolocator.getCurrentPosition();
      await _driverStatusService.updateMyLocation(
        position.latitude,
        position.longitude,
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}