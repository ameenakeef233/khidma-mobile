import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../services/driver_status_service.dart';

class DriverLocationBroadcaster extends StatefulWidget {
  const DriverLocationBroadcaster({
    super.key,
    required this.child,
    this.service,
    this.enabled = true,
    this.positionReader,
  });

  final Widget child;
  final DriverStatusService? service;
  final bool enabled;
  final Future<Position> Function()? positionReader;

  @override
  State<DriverLocationBroadcaster> createState() =>
      _DriverLocationBroadcasterState();
}

class _DriverLocationBroadcasterState extends State<DriverLocationBroadcaster>
    with WidgetsBindingObserver {
  static const _readTimeout = Duration(seconds: 10);
  late final _driverStatusService = widget.service ?? DriverStatusService();
  Timer? _timer;
  Object? _pending;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground = _canRun(WidgetsBinding.instance.lifecycleState);
    if (widget.enabled) _start();
  }

  @override
  void didUpdateWidget(DriverLocationBroadcaster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled == widget.enabled) return;
    _stop();
    if (widget.enabled) _start();
  }

  bool _canRun(AppLifecycleState? state) =>
      state != AppLifecycleState.paused &&
      state != AppLifecycleState.hidden &&
      state != AppLifecycleState.detached;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = _canRun(state);
    if (!_foreground) {
      _stop();
    } else if (widget.enabled && _timer == null) {
      _start();
    }
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    // A position requested before going offline or leaving this screen must
    // not later be published for a new mode or session.
    _pending = null;
  }

  void _start() {
    if (!_foreground) return;
    _pushLocation();
    _timer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _pushLocation(),
    );
  }

  Future<void> _pushLocation() async {
    if (!mounted || !widget.enabled || !_foreground || _pending != null) return;
    final request = Object();
    _pending = request;
    try {
      final position = await (widget.positionReader?.call() ??
              Geolocator.getCurrentPosition(
                locationSettings: const LocationSettings(
                  accuracy: LocationAccuracy.high,
                  timeLimit: _readTimeout,
                ),
              ))
          .timeout(_readTimeout);
      if (!mounted || !widget.enabled || _pending != request) return;
      await _driverStatusService.updateMyLocation(
        position.latitude,
        position.longitude,
      );
    } catch (_) {
      // Retry on the next scheduled update.
    } finally {
      if (_pending == request) _pending = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
