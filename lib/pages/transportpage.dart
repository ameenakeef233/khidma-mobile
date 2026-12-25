import '../widgets/destination_remark.dart';
import 'carpool_page.dart';
import '../widgets/passenger_journey_gate.dart';
import '../widgets/job_handoff_widgets.dart';
import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../models/route_result.dart';
import '../models/transport_booking.dart';
import '../models/selected_location.dart';
import '../services/booking_service.dart';
import '../services/fare_service.dart';
import '../services/routes_service.dart';
import '../services/route_preview_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/location_autocomplete_field.dart';
import '../widgets/section_header.dart';

import 'dart:async';

import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../services/driver_status_service.dart';
import '../models/delivery_request.dart';
import '../services/delivery_service.dart';
import '../services/delivery_fare_service.dart';
import 'delivery_detail_page.dart';
import 'delivery_finding_runner_page.dart';
import 'delivery_request_page.dart';
import '../widgets/trip_ui.dart';
import '../services/places_service.dart';
import '../widgets/app_overlay.dart';
import '../widgets/live_driver_distance_card.dart';
import '../widgets/navigate_button.dart';
import '../widgets/sos_button.dart';
import '../widgets/solo_ride_review.dart';

class TransportPage extends StatelessWidget {
  const TransportPage({
    super.key,
    this.initialMode = 0,
    this.initialDestination,
    this.reviewOnReady = false,
  });
  final SelectedLocation? initialDestination;
  final bool reviewOnReady;
  final int initialMode;
  @override
  Widget build(BuildContext context) {
    if (AppModeService.currentMode == AppMode.driver)
      return const ModeRestrictedPage(requiredMode: AppMode.normal);
    if (initialMode == 1)
      return CarpoolPage(initialDestination: initialDestination);
    return Scaffold(
      backgroundColor: context.khidma.background,
      resizeToAvoidBottomInset: false,
      appBar: AppBar(title: const Text('Private Ride'), actions: const []),
      body: PassengerJourneyGate(
        builder: (context, activeBooking) => _SoloMode(
          initialDestination: initialDestination,
          reviewOnReady: reviewOnReady,
          activeBooking: activeBooking,
        ),
      ),
    );
  }
}

class _ActiveTripSheet extends StatefulWidget {
  const _ActiveTripSheet({
    required this.booking,
    this.isDriver = false,
    this.route,
    super.key,
  });
  final TransportBooking booking;
  final bool isDriver;
  final RouteResult? route;

  @override
  State<_ActiveTripSheet> createState() => _ActiveTripSheetState();
}

class _ActiveTripSheetState extends State<_ActiveTripSheet> {
  bool _cancelling = false;
  bool _advancing = false;

  String get _title {
    switch (widget.booking.status) {
      case 'finding_driver':
        return 'Finding a driver';
      case 'accepted':
        return widget.isDriver
            ? 'Heading to pick up passenger'
            : 'Driver is heading to pickup';
      case 'in_progress':
        return 'On the way';
      default:
        return 'Trip active';
    }
  }

  String get _subtitle {
    switch (widget.booking.status) {
      case 'finding_driver':
        return 'Khidma is finding a driver for your trip.';
      case 'accepted':
        return widget.isDriver
            ? 'Navigate to the pickup location and start the trip once the passenger is onboard.'
            : 'The driver is heading to the pickup location. Please be ready.';
      case 'in_progress':
        return 'Your trip is in progress to the destination.';
      default:
        return 'Your trip status will be updated here.';
    }
  }

  Future<void> _cancel() async {
    if (_cancelling || _advancing) return;
    setState(() => _cancelling = true);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cancel booking?'),
          content: Text(
            widget.booking.status == 'accepted'
                ? 'The driver is heading to pickup. Are you sure you want to cancel?'
                : 'We will stop looking for a driver.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep booking'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Yes, cancel'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      await AppOverlay.run(
        'Cancelling booking...',
        () => BookingService().cancelBooking(widget.booking.id),
      );
      await AppOverlay.success(
        'Booking cancelled',
        'Your booking has been cancelled.',
      );
    } on BookingException catch (e) {
      AppOverlay.error('Could not cancel booking', e.message);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _advanceTrip() async {
    if (_advancing || _cancelling) return;
    final b = widget.booking;
    if (b.status != 'accepted' && b.status != 'in_progress') return;
    setState(() => _advancing = true);
    try {
      final starting = b.status == 'accepted';
      if (!starting) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Complete trip?'),
            content: const Text(
              'Make sure the passenger has reached the destination.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('No'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Yes, complete'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      }
      await AppOverlay.run(
        starting ? 'Starting trip...' : 'Completing trip...',
        () async {
          if (starting) {
            await BookingService().startTrip(b.id);
          } else {
            await BookingService().completeTrip(b.id);
          }
        },
      );
      await AppOverlay.success(
        starting ? 'Trip started' : 'Trip completed',
        starting ? 'Your trip has started.' : 'Your trip is complete.',
      );
    } on BookingException catch (e) {
      if (mounted) await AppOverlay.error('Unable to update trip', e.message);
    } finally {
      if (mounted) setState(() => _advancing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final onTrip = b.status == 'in_progress';
    final canCancel = b.status == 'finding_driver' || b.status == 'accepted';
    final targetLat = onTrip ? (b.destinationLat ?? b.pickupLat) : b.pickupLat;
    final targetLng = onTrip ? (b.destinationLng ?? b.pickupLng) : b.pickupLng;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SizeTransition(sizeFactor: animation, child: child),
      ),
      child: Container(
        key: ValueKey('${b.status}-${b.driverId}'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        decoration: BoxDecoration(
          color: context.khidma.card,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFE6EAE7)),
          boxShadow: KhidmaLayout.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (b.driverChangedAt != null && !widget.isDriver)
              const DriverChangedNotice(),
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: onTrip
                        ? context.khidma.accent
                        : b.status == 'accepted'
                        ? context.khidma.actionSurface
                        : Colors.orange,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    _title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: context.khidma.ink,
                    ),
                  ),
                ),
                if (onTrip) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 76,
                    child: SosButton(
                      referenceType: 'transport_booking',
                      referenceId: b.id,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 5),
            Text(
              _subtitle,
              style: TextStyle(color: context.khidma.mutedInk, height: 1.35),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _SummaryTile(
                  icon: Icons.straighten,
                  label: 'Distance',
                  value:
                      '${(widget.route?.distanceKm ?? b.distanceKm).toStringAsFixed(1)} km',
                ),
                const SizedBox(width: 6),
                _SummaryTile(
                  icon: Icons.schedule,
                  label: 'Time',
                  value: widget.route == null
                      ? '--'
                      : formatDuration(widget.route!.duration),
                ),
                const SizedBox(width: 6),
                _SummaryTile(
                  icon: Icons.payments_outlined,
                  label: 'Fare',
                  value: 'RM ${b.fare.toStringAsFixed(2)}',
                  highlight: true,
                ),
              ],
            ),
            const SizedBox(height: 14),
            TripStepper(status: b.status),
            const SizedBox(height: 16),
            if (b.driverId == null)
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: context.khidma.card,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Row(
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Waiting for a driver to accept your booking...',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              PersonChip(
                userId: widget.isDriver ? b.riderId : b.driverId!,
                subtitle: widget.isDriver ? 'Passenger' : 'Driver Khidma',
              ),
              const SizedBox(height: 12),
              LiveDriverDistanceCard(
                driverId: b.driverId!,
                targetLat: targetLat,
                targetLng: targetLng,
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: context.khidma.card,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ActiveTripLocationRow(
                    icon: Icons.circle,
                    color: context.khidma.accent,
                    label: 'Pickup',
                    location: b.pickupName,
                  ),
                  const SizedBox(height: 10),
                  _ActiveTripLocationRow(
                    icon: Icons.location_on,
                    color: context.khidma.primary,
                    label: 'Destination',
                    location: b.destinationName,
                  ),
                  DestinationRemark(remark: b.destinationRemark),
                ],
              ),
            ),
            if (widget.isDriver && (b.status == 'accepted' || onTrip)) ...[
              const SizedBox(height: 12),
              NavigateButton(booking: b),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _advancing ? null : _advanceTrip,
                  icon: _advancing
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.khidma.card,
                          ),
                        )
                      : Icon(
                          onTrip
                              ? Icons.flag_rounded
                              : Icons.play_arrow_rounded,
                        ),
                  label: Text(
                    _advancing
                        ? 'Please wait...'
                        : onTrip
                        ? 'COMPLETE TRIP'
                        : 'START TRIP',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: onTrip
                        ? context.khidma.actionSurface
                        : kBlue,
                  ),
                ),
              ),
            ],

            if (canCancel && !widget.isDriver) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _cancelling ? null : _cancel,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    minimumSize: const Size.fromHeight(44),
                  ),
                  child: _cancelling
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Cancel booking'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActiveTripLocationRow extends StatelessWidget {
  const _ActiveTripLocationRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.location,
  });
  final IconData icon;
  final Color color;
  final String label;
  final String location;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: color, size: 15),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: context.khidma.mutedInk,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              location,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ],
  );
}

class _SoloMode extends StatefulWidget {
  const _SoloMode({
    super.key,
    this.activeBooking,
    this.activeBookingIsDriver = false,
    this.initialDestination,
    this.reviewOnReady = false,
  });
  final SelectedLocation? initialDestination;
  final bool reviewOnReady;

  final TransportBooking? activeBooking;
  final bool activeBookingIsDriver;

  @override
  State<_SoloMode> createState() => _SoloModeState();
}

class _SoloModeState extends State<_SoloMode> with WidgetsBindingObserver {
  final _destinationRemarkController = TextEditingController();
  bool _quickReviewOpened = false;
  final _availableDriverCount = ValueNotifier<int>(0);
  static const _sheetDefault = 0.6;
  static const _collapsedPx = 220.0;
  int? _pinTarget; // 0 = pickup, 1 = destination
  double _sheetMinNow = 0.25;
  final _routesService = RoutesService();
  final _bookingService = BookingService();
  final _driverStatusService = DriverStatusService();
  int _activeDriverCount = 0;
  StreamSubscription<int>? _activeCountSub;
  StreamSubscription<Map<String, double>?>? _driverLocationSub;
  Timer? _driverMarkerTimer;
  LatLng? _liveDriverLocation;
  LatLng? _displayDriverLocation;
  RouteResult? _activeRoute;
  List<LatLng> _bookedRoute = [];
  bool _bookedRouteLoading = false, _bookedRouteFailed = false;
  int _bookedRouteGeneration = 0;
  DateTime? _lastActiveRouteFetch;
  bool _activeRouteFetching = false;
  int _activeRouteGeneration = 0;
  String? _subscribedDriverId;
  SelectedLocation? _pickup;
  SelectedLocation? _destination;
  RouteResult? _route;
  int _routeGeneration = 0;
  bool _isRouteLoading = false;
  String? _routeError;
  bool _isBooking = false;
  DateTime _selectedDate = DateTime.now();
  double? _currentLat;
  double? _currentLng;
  // 0 = ASAP, 1-3 = quick slots, 4 = custom (UI state sahaja)
  int _timeChipIndex = 0;

  GoogleMapController? _mapController;
  String _lastCameraKey = '';

  final _sheetController = DraggableScrollableController();
  bool _keyboardWasOpen = false;
  double _sheetMaxNow = 0.8;
  static const _pickupMarkerId = MarkerId('pickup');
  static const _destMarkerId = MarkerId('destination');
  static const _campus = LatLng(2.2213407, 102.4531015);
  static const _blue = KhidmaColors.primary;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sheetController.addListener(_handleSheetExtentChanged);
    _syncActiveBooking(widget.activeBooking);
    if (widget.activeBooking == null) _destination = widget.initialDestination;
    _loadCurrentLocationOnce();
    _activeCountSub = _driverStatusService.watchActiveDriverCount().listen(
      (count) {
        if (mounted) {
          _availableDriverCount.value = count;
          setState(() => _activeDriverCount = count);
        }
      },
      onError: (Object error) {
        // Driver availability is supplemental UI; a transient realtime channel
        // failure must not become an unhandled exception for the booking flow.
      },
    );
  }

  @override
  void didUpdateWidget(covariant _SoloMode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeBooking == null &&
        oldWidget.initialDestination != widget.initialDestination &&
        widget.initialDestination != null) {
      _setDestination(widget.initialDestination!);
    }
    if (oldWidget.activeBooking?.id != widget.activeBooking?.id ||
        oldWidget.activeBooking?.status != widget.activeBooking?.status ||
        oldWidget.activeBooking?.pickupPhase !=
            widget.activeBooking?.pickupPhase ||
        oldWidget.activeBooking?.driverId != widget.activeBooking?.driverId) {
      _activeRouteGeneration++;
      _activeRoute = null;
      _lastActiveRouteFetch = null;
      _syncActiveBooking(widget.activeBooking);
      if (_liveDriverLocation != null && widget.activeBooking != null) {
        _refreshActiveRoute(widget.activeBooking!, _liveDriverLocation!);
      }
    }
  }

  void _syncActiveBooking(TransportBooking? booking) {
    _bookedRouteGeneration++;
    _bookedRoute = [];
    _bookedRouteLoading = false;
    _bookedRouteFailed = false;
    _routeGeneration++;
    _route = null;
    _routeError = null;
    _isRouteLoading = false;
    if (booking == null) {
      _driverLocationSub?.cancel();
      _driverMarkerTimer?.cancel();
      _subscribedDriverId = null;
      _liveDriverLocation = null;
      _displayDriverLocation = null;
      _activeRoute = null;
      _pickup = null;
      _destination = null;
      return;
    }
    _pickup = SelectedLocation(
      placeId: 'active_pickup',
      name: booking.pickupName,
      address: booking.pickupName,
      latitude: booking.pickupLat,
      longitude: booking.pickupLng,
    );
    _destination = null;
    if (booking.destinationLat != null && booking.destinationLng != null) {
      _destination = SelectedLocation(
        placeId: 'active_destination',
        name: booking.destinationName,
        address: booking.destinationName,
        latitude: booking.destinationLat!,
        longitude: booking.destinationLng!,
      );
    }
    if (booking.driverId != _subscribedDriverId) {
      _driverLocationSub?.cancel();
      _driverMarkerTimer?.cancel();
      _subscribedDriverId = booking.driverId;
      _liveDriverLocation = null;
      _displayDriverLocation = null;
      if (booking.driverId != null) {
        _driverLocationSub = _driverStatusService
            .watchDriverLocation(booking.driverId!)
            .listen(
              (loc) {
                if (!mounted || _subscribedDriverId != booking.driverId) return;
                if (loc == null) {
                  _clearLiveDriverLocation();
                  return;
                }
                final next = LatLng(loc['lat']!, loc['lng']!);
                setState(() => _liveDriverLocation = next);
                _animateDriverMarker(next);
                final current = widget.activeBooking;
                if (current != null) _refreshActiveRoute(current, next);
              },
              onError: (Object error) {
                if (_subscribedDriverId == booking.driverId)
                  _clearLiveDriverLocation();
              },
              onDone: () {
                if (_subscribedDriverId == booking.driverId)
                  _clearLiveDriverLocation();
              },
            );
      }
    }
    if (booking.driverId == null) _activeRoute = null;
    _loadBookedRoute();
  }

  Future<void> _loadBookedRoute() async {
    final pickup = _pickup, destination = _destination;
    final generation = ++_bookedRouteGeneration;
    if (pickup == null ||
        destination == null ||
        (pickup.latitude == destination.latitude &&
            pickup.longitude == destination.longitude)) {
      return;
    }
    setState(() {
      _bookedRouteLoading = true;
      _bookedRouteFailed = false;
    });
    try {
      final points = await RoutePreviewService.shared.load(
        pickup: pickup,
        destination: destination,
      );
      if (!mounted || generation != _bookedRouteGeneration) return;
      setState(() {
        _bookedRoute = points;
        _bookedRouteLoading = false;
      });
    } catch (_) {
      if (!mounted || generation != _bookedRouteGeneration) return;
      setState(() {
        _bookedRouteLoading = false;
        _bookedRouteFailed = true;
      });
    }
  }

  void _clearLiveDriverLocation() {
    if (!mounted) return;
    _driverMarkerTimer?.cancel();
    setState(() {
      _activeRouteGeneration++;
      _liveDriverLocation = null;
      _displayDriverLocation = null;
      _activeRoute = null;
      _lastActiveRouteFetch = null;
    });
  }

  void _animateDriverMarker(LatLng target) {
    _driverMarkerTimer?.cancel();
    final from = _displayDriverLocation ?? target;
    if (from == target) {
      setState(() => _displayDriverLocation = target);
      return;
    }
    const steps = 16;
    var step = 0;
    _driverMarkerTimer = Timer.periodic(const Duration(milliseconds: 35), (
      timer,
    ) {
      step++;
      final t = Curves.easeOutCubic.transform(step / steps);
      final next = LatLng(
        from.latitude + (target.latitude - from.latitude) * t,
        from.longitude + (target.longitude - from.longitude) * t,
      );
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _displayDriverLocation = next);
      if (step >= steps) timer.cancel();
    });
  }

  Future<void> _refreshActiveRoute(
    TransportBooking booking,
    LatLng driver,
  ) async {
    final target =
        booking.status == 'in_progress' || booking.pickupPhase == 'picked_up'
        ? _destination
        : _pickup;
    if (target == null || _activeRouteFetching) return;
    final last = _lastActiveRouteFetch;
    if (last != null && DateTime.now().difference(last).inSeconds < 25) return;
    _activeRouteFetching = true;
    final generation = _activeRouteGeneration;
    _lastActiveRouteFetch = DateTime.now();
    try {
      final route = await _routesService.computeRoute(
        pickup: SelectedLocation(
          placeId: 'driver_live',
          name: 'Driver',
          address: '',
          latitude: driver.latitude,
          longitude: driver.longitude,
        ),
        destination: target,
      );
      if (mounted &&
          generation == _activeRouteGeneration &&
          widget.activeBooking?.id == booking.id)
        setState(() => _activeRoute = route);
    } catch (_) {
      // Keep the last road route or the booked journey preview.
    } finally {
      _activeRouteFetching = false;
      final current = widget.activeBooking;
      final location = _liveDriverLocation;
      if (mounted &&
          generation != _activeRouteGeneration &&
          current != null &&
          location != null) {
        _refreshActiveRoute(current, location);
      }
    }
  }

  @override
  void dispose() {
    _destinationRemarkController.dispose();
    _availableDriverCount.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _sheetController.removeListener(_handleSheetExtentChanged);
    _driverLocationSub?.cancel();
    _driverMarkerTimer?.cancel();
    _activeCountSub?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  void _handleSheetExtentChanged() {
    if (mounted) setState(() {});
  }

  // Keyboard buka -> sheet naik. Keyboard tutup -> sheet turun.
  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final open = View.of(context).viewInsets.bottom > 0;
    if (open == _keyboardWasOpen) return;
    _keyboardWasOpen = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pinTarget != null) return;
      if (!mounted || !_sheetController.isAttached) return;
      _sheetController.animateTo(
        open ? _sheetMaxNow : _sheetDefault,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _loadCurrentLocationOnce() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('LOCATION: Location services OFF');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever ||
          permission == LocationPermission.denied) {
        debugPrint('LOCATION: permission rejected');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
        ),
      );
      debugPrint(
        'LOCATION: received ${position.latitude}, ${position.longitude}',
      );
      if (mounted) {
        setState(() {
          _currentLat = position.latitude;
          _currentLng = position.longitude;
          if (widget.activeBooking == null && _pickup == null) {
            _pickup = SelectedLocation(
              placeId: 'current_location',
              name: 'Current location',
              address: '',
              latitude: position.latitude,
              longitude: position.longitude,
            );
          }
        });
        if (widget.activeBooking == null &&
            _pickup != null &&
            _destination != null)
          await _updateRoute();
      }
    } catch (error) {
      debugPrint('LOCATION ERROR: $error');
    }
  }

  Future<void> _setPickup(SelectedLocation location) async {
    setState(() {
      _pickup = location;
      _route = null;
      _routeError = null;
    });
    await _updateRoute();
  }

  Future<void> _setDestination(SelectedLocation location) async {
    setState(() {
      _destination = location;
      _route = null;
      _routeError = null;
    });
    await _updateRoute();
  }

  Future<void> _swap() async {
    setState(() {
      final p = _pickup;
      _pickup = _destination;
      _destination = p;
      _route = null;
      _routeError = null;
    });
    await _updateRoute();
  }

  Future<void> _pickDate() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDate),
    );
    if (pickedTime == null) return;

    setState(() {
      _selectedDate = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  String get _formattedDate {
    final now = DateTime.now();
    final isToday =
        _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final datePart = isToday
        ? 'Today'
        : '${_selectedDate.day} ${months[_selectedDate.month - 1]}';

    final hour24 = _selectedDate.hour;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final minute = _selectedDate.minute.toString().padLeft(2, '0');
    final timePart = '$hour12:$minute $period';

    return '$datePart · $timePart';
  }

  Future<void> _updateRoute() async {
    final generation = ++_routeGeneration;
    if (_pickup == null || _destination == null) {
      setState(() {
        _route = null;
        _isRouteLoading = false;
      });
      return;
    }
    setState(() {
      _isRouteLoading = true;
      _routeError = null;
    });
    try {
      final route = await _routesService.computeRoute(
        pickup: _pickup!,
        destination: _destination!,
      );
      if (mounted && generation == _routeGeneration)
        setState(() => _route = route);
    } on RoutesException catch (error) {
      if (mounted && generation == _routeGeneration)
        setState(() {
          _routeError = error.message;
          _route = null;
        });
    } finally {
      if (mounted && generation == _routeGeneration)
        setState(() => _isRouteLoading = false);
    }
    if (mounted &&
        widget.reviewOnReady &&
        !_quickReviewOpened &&
        widget.activeBooking == null &&
        _pickup?.placeId == 'current_location' &&
        _route != null) {
      _quickReviewOpened = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _confirmBooking();
      });
    }
  }

  Future<void> _confirmBooking() async {
    if (_isBooking ||
        _isRouteLoading ||
        _pickup == null ||
        _destination == null ||
        _route == null ||
        widget.activeBooking != null)
      return;
    final pickup = _pickup!, destination = _destination!, route = _route!;
    final fare = FareService.estimate(route.distanceKm);
    if (_timeChipIndex != 0 && !_selectedDate.isAfter(DateTime.now())) {
      AppOverlay.error(
        'Choose a pickup time',
        'That time has passed. Choose ASAP or a future pickup time.',
      );
      return;
    }
    setState(() => _isBooking = true);
    try {
      final confirmed = await showModalBottomSheet<bool>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: context.khidma.background,
        builder: (_) => ValueListenableBuilder<int>(
          valueListenable: _availableDriverCount,
          builder: (context, count, _) => SoloRideReview(
            canConfirm: count > 0,
            pickup: pickup,
            destination: destination,
            remarkController: _destinationRemarkController,
            distanceKm: route.distanceKm,
            fare: fare,
            pickupTime: _timeChipIndex == 0 ? 'ASAP' : _formattedDate,
          ),
        ),
      );
      if (!mounted || confirmed != true || widget.activeBooking != null) return;
      if (_activeDriverCount <= 0) {
        AppOverlay.error(
          'No drivers online',
          'Try again when a driver is available.',
        );
        return;
      }
      final scheduledAt = _timeChipIndex == 0 ? DateTime.now() : _selectedDate;
      if (_timeChipIndex != 0 && !scheduledAt.isAfter(DateTime.now())) {
        AppOverlay.error(
          'Choose a pickup time',
          'That time has passed. Please choose another pickup time.',
        );
        return;
      }
      await AppOverlay.run(
        'Requesting your ride...',
        () => _bookingService.createBooking(
          pickupName: pickup.name,
          pickupLat: pickup.latitude,
          pickupLng: pickup.longitude,
          destinationName: destination.name,
          destinationRemark: _destinationRemarkController.text,
          destinationLat: destination.latitude,
          destinationLng: destination.longitude,
          distanceKm: route.distanceKm,
          fare: fare,
          scheduledAt: scheduledAt,
        ),
      );
      // TransportPage's booking stream switches the existing map sheet into active-trip mode.
      // Keep the user on this page so the map remains visible.
    } on BookingException catch (error) {
      AppOverlay.error('Could not request ride', error.message);
    } catch (_) {
      AppOverlay.error(
        'Could not request ride',
        'Check your connection and try again.',
      );
    } finally {
      if (mounted) setState(() => _isBooking = false);
    }
  }

  List<DateTime> get _quickSlots {
    final now = DateTime.now();
    final add = 10 - (now.minute % 10);
    final first = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    ).add(Duration(minutes: add));
    return [
      first,
      first.add(const Duration(minutes: 10)),
      first.add(const Duration(minutes: 20)),
    ];
  }

  String _hhmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  Future<void> _onCustomTimeTap() async {
    final before = _selectedDate;
    await _pickDate();
    if (mounted && _selectedDate != before) {
      setState(() => _timeChipIndex = 4);
    }
  }

  Widget _buildPickupTimeChips() {
    final slots = _quickSlots;
    final scaler = MediaQuery.textScalerOf(context);
    return SizedBox(
      height: (20 + scaler.scale(11) * 1.5 + scaler.scale(16) * 1.5)
          .clamp(64, double.infinity)
          .toDouble(),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _TimeChip(
            topLabel: 'ASAP',
            label: _hhmm(DateTime.now()),
            selected: _timeChipIndex == 0,
            onTap: () => setState(() {
              _timeChipIndex = 0;
              _selectedDate = DateTime.now();
            }),
          ),
          for (int i = 0; i < slots.length; i++)
            _TimeChip(
              label: _hhmm(slots[i]),
              selected: _timeChipIndex == i + 1,
              onTap: () => setState(() {
                _timeChipIndex = i + 1;
                _selectedDate = slots[i];
              }),
            ),
          _TimeChip(
            topLabel: _timeChipIndex == 4 ? 'CUSTOM' : null,
            label: _timeChipIndex == 4 ? _formattedDate : 'Custom',
            icon: _timeChipIndex == 4 ? null : Icons.calendar_today_outlined,
            selected: _timeChipIndex == 4,
            onTap: _onCustomTimeTap,
          ),
        ],
      ),
    );
  }

  Widget _buildRouteTimeline() {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 26),
              child: Column(
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: context.khidma.card,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: context.khidma.accent,
                        width: 4,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Container(width: 3, color: context.khidma.accent),
                  ),
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: context.khidma.card,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: context.khidma.primary,
                        width: 4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              children: [
                LocationAutocompleteField(
                  searchLatitude: _currentLat ?? 2.2213407,
                  searchLongitude: _currentLng ?? 102.4531015,
                  label: 'Pickup location',
                  icon: Icons.my_location_rounded,
                  selectedLocation: _pickup,
                  onChanged: () {
                    setState(() {
                      _pickup = null;
                      _route = null;
                      _routeError = null;
                    });
                    _updateRoute();
                  },
                  onSelected: _setPickup,
                  currentLatitude: _currentLat,
                  currentLongitude: _currentLng,
                  onPinTap: () => _startPin(0),
                ),
                const SizedBox(height: 12),
                LocationAutocompleteField(
                  searchLatitude: _currentLat ?? 2.2213407,
                  searchLongitude: _currentLng ?? 102.4531015,
                  label: _pickup == null
                      ? 'Destination (set pickup first)'
                      : 'Destination',
                  showCurrentLocation: false,
                  icon: Icons.location_on_outlined,
                  selectedLocation: _destination,
                  onChanged: () {
                    setState(() {
                      _destination = null;
                      _route = null;
                      _routeError = null;
                    });
                    _updateRoute();
                  },
                  onSelected: _setDestination,
                  currentLatitude: _currentLat,
                  currentLongitude: _currentLng,
                  enabled: _pickup != null,
                  onPinTap: () => _startPin(1),
                ),
                const SizedBox(height: 12),
                DestinationRemarkField(
                  controller: _destinationRemarkController,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  LatLng _ll(SelectedLocation l) => LatLng(l.latitude, l.longitude);

  // Auto-fit kamera bila pickup/destination/route berubah (tanpa ubah function sedia ada)
  void _syncCamera(List<LatLng> routePoints) {
    final key =
        '${_pickup?.latitude},${_pickup?.longitude}|${_destination?.latitude},${_destination?.longitude}|${_activeRoute?.encodedPolyline.hashCode}|${_route?.encodedPolyline.hashCode}|${_bookedRoute.hashCode}|$_currentLat';
    if (key == _lastCameraKey) return;
    _lastCameraKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) => _fitAll(routePoints));
  }

  Future<void> _fitAll(List<LatLng> routePoints) async {
    final c = _mapController;
    if (c == null || !mounted) return;

    final pts = <LatLng>[
      ...routePoints,
      if (widget.activeBooking != null && _displayDriverLocation != null)
        _displayDriverLocation!,
      if (_pickup != null) _ll(_pickup!),
      if (_destination != null) _ll(_destination!),
    ];

    try {
      if (pts.isEmpty) {
        if (_currentLat != null && _currentLng != null) {
          await c.animateCamera(
            CameraUpdate.newLatLngZoom(LatLng(_currentLat!, _currentLng!), 15),
          );
        }
        return;
      }

      double minLat = pts.first.latitude, maxLat = pts.first.latitude;
      double minLng = pts.first.longitude, maxLng = pts.first.longitude;
      for (final p in pts) {
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLng) minLng = p.longitude;
        if (p.longitude > maxLng) maxLng = p.longitude;
      }

      if (minLat == maxLat && minLng == maxLng) {
        await c.animateCamera(CameraUpdate.newLatLngZoom(pts.first, 16.5));
        return;
      }
      await c.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(minLat, minLng),
            northeast: LatLng(maxLat, maxLng),
          ),
          60,
        ),
      );
    } catch (_) {}
  }

  // Tekan lokasi -> map gerak ke pin exact + tunjuk label
  Future<void> _focusOn(SelectedLocation loc, MarkerId id) async {
    final c = _mapController;
    if (c == null) return;
    try {
      await c.animateCamera(CameraUpdate.newLatLngZoom(_ll(loc), 17.5));
      await c.showMarkerInfoWindow(id);
    } catch (_) {}
  }

  void _startPin(int target) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _pinTarget = target);
    Future.delayed(const Duration(milliseconds: 350), () {
      if (!mounted || _pinTarget == null || !_sheetController.isAttached) {
        return;
      }
      _sheetController.animateTo(
        _sheetMinNow,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _cancelPin() {
    setState(() => _pinTarget = null);
    if (_sheetController.isAttached) {
      _sheetController.animateTo(
        _sheetDefault,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _applyPin(int target, LatLng p) async {
    String name;
    try {
      name = await PlacesService().reverseGeocode(p.latitude, p.longitude);
    } catch (_) {
      name = 'Pinned location';
    }
    if (!mounted) return;
    final loc = SelectedLocation(
      placeId: 'pin_${p.latitude}_${p.longitude}',
      name: name,
      address: '',
      latitude: p.latitude,
      longitude: p.longitude,
    );
    if (target == 0) {
      await _setPickup(loc);
    } else {
      await _setDestination(loc);
    }
  }

  void _onMapTap(LatLng p) {
    final t = _pinTarget;
    if (t == null) return;
    _cancelPin();
    _applyPin(t, p);
  }

  @override
  Widget build(BuildContext context) {
    final livePoints = decodeRoutePolyline(_activeRoute?.encodedPolyline ?? '');
    final routePoints = widget.activeBooking != null
        ? (livePoints.length >= 2 ? livePoints : _bookedRoute)
        : decodeRoutePolyline(_route?.encodedPolyline ?? '');
    _syncCamera(routePoints);

    final buttonLabel = _activeDriverCount == 0
        ? 'No active drivers'
        : (_route == null
              ? 'Select pickup & destination'
              : (_isBooking ? 'Please wait...' : 'Review ride'));
    final topInset = MediaQuery.of(context).padding.top;
    final active = _activeDriverCount > 0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        final minSize = (_collapsedPx / h).clamp(0.18, 0.36).toDouble();
        final maxSize = ((h - topInset - 24) / h).clamp(0.6, 0.95).toDouble();
        _sheetMaxNow = maxSize;
        _sheetMinNow = minSize;

        return Stack(
          children: [
            // MAP
            Positioned.fill(
              child: GoogleMap(
                style: context.khidma.mapStyle,
                initialCameraPosition: CameraPosition(
                  target: (_currentLat != null && _currentLng != null)
                      ? LatLng(_currentLat!, _currentLng!)
                      : _campus,
                  zoom: 15,
                ),
                padding: EdgeInsets.only(
                  top: topInset + 60,
                  bottom:
                      h *
                          (_sheetController.isAttached
                              ? _sheetController.size
                              : _sheetDefault) +
                      12,
                ),
                onMapCreated: (controller) {
                  _mapController = controller;
                  _fitAll(routePoints);
                },
                onTap: widget.activeBooking == null ? _onMapTap : null,
                markers: widget.activeBooking != null
                    ? {
                        Marker(
                          markerId: _pickupMarkerId,
                          position: _ll(_pickup!),
                          icon: BitmapDescriptor.defaultMarkerWithHue(
                            BitmapDescriptor.hueOrange,
                          ),
                          infoWindow: InfoWindow(
                            title: 'Pickup',
                            snippet: widget.activeBooking!.pickupName,
                          ),
                        ),
                        if (_destination != null)
                          Marker(
                            markerId: _destMarkerId,
                            position: _ll(_destination!),
                            icon: BitmapDescriptor.defaultMarkerWithHue(
                              BitmapDescriptor.hueRose,
                            ),
                            infoWindow: InfoWindow(
                              title: 'Destination',
                              snippet: widget.activeBooking!.destinationName,
                            ),
                          ),
                        if (_displayDriverLocation != null)
                          Marker(
                            markerId: const MarkerId('live_driver'),
                            position: _displayDriverLocation!,
                            icon: BitmapDescriptor.defaultMarkerWithHue(
                              BitmapDescriptor.hueOrange,
                            ),
                            infoWindow: const InfoWindow(
                              title: 'Driver live location',
                            ),
                          ),
                      }
                    : {
                        if (_pickup != null)
                          Marker(
                            markerId: _pickupMarkerId,
                            position: _ll(_pickup!),
                            draggable: true,
                            onDragEnd: (p) => _applyPin(0, p),
                            icon: BitmapDescriptor.defaultMarkerWithHue(
                              BitmapDescriptor.hueOrange,
                            ),
                            infoWindow: InfoWindow(
                              title: 'PICKUP',
                              snippet: _pickup!.name,
                            ),
                          ),
                        if (_destination != null)
                          Marker(
                            markerId: _destMarkerId,
                            position: _ll(_destination!),
                            draggable: true,
                            onDragEnd: (p) => _applyPin(1, p),
                            icon: BitmapDescriptor.defaultMarkerWithHue(
                              BitmapDescriptor.hueRose,
                            ),
                            infoWindow: InfoWindow(
                              title: 'DROPOFF',
                              snippet: _destination!.name,
                            ),
                          ),
                      },
                polylines: routePoints.isEmpty
                    ? {}
                    : {
                        Polyline(
                          polylineId: const PolylineId('route'),
                          points: routePoints,
                          color: _blue,
                          width: 6,
                          startCap: Cap.roundCap,
                          endCap: Cap.roundCap,
                          jointType: JointType.round,
                        ),
                      },
                myLocationEnabled: _currentLat != null,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                mapToolbarEnabled: false,
                compassEnabled: false,
              ),
            ),

            if (widget.activeBooking != null &&
                routePoints.isEmpty &&
                (_bookedRouteLoading || _bookedRouteFailed))
              Positioned(
                top: topInset + 12,
                left: 16,
                right: 16,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Material(
                    color: context.khidma.card,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              _bookedRouteLoading
                                  ? 'Loading route…'
                                  : 'Route unavailable',
                            ),
                          ),
                          if (_bookedRouteFailed)
                            TextButton(
                              onPressed: _loadBookedRoute,
                              child: const Text('Retry'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // BANNER MOD PIN
            if (_pinTarget != null)
              Positioned(
                top: topInset + 12,
                left: 16,
                right: 16,
                child: Material(
                  color: context.khidma.actionSurface,
                  elevation: 6,
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.push_pin,
                          color: Colors.white,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _pinTarget == 0
                                ? 'Tap the map to set pickup'
                                : 'Tap the map to set destination',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _cancelPin,
                          child: Text(
                            'Cancel',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // SHEET
            DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: _sheetDefault,
              minChildSize: minSize,
              maxChildSize: maxSize,
              snap: true,
              snapSizes: const [_sheetDefault],
              builder: (context, scrollController) {
                return Container(
                  decoration: BoxDecoration(
                    color: context.khidma.card,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(30),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.10),
                        blurRadius: 24,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 10, 20, 92),
                          children: [
                            Center(
                              child: Container(
                                width: 44,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE0D3C8),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            if (widget.activeBooking != null)
                              _ActiveTripSheet(
                                booking: widget.activeBooking!,
                                isDriver: widget.activeBookingIsDriver,
                                route: _activeRoute,
                              )
                            else ...[
                              Text(
                                'Your own ride, ready when you are.',
                                style: TextStyle(
                                  color: context.khidma.mutedInk,
                                ),
                              ),
                              const SizedBox(height: 18),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Your trip',
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                            color: context.khidma.ink,
                                          ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? context.khidma.softGreen
                                          : const Color(0xFFFFE8E6),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.circle,
                                          size: 8,
                                          color: active
                                              ? Colors.green
                                              : Colors.red,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          active
                                              ? '$_activeDriverCount driver'
                                              : 'No driver',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                            color: active
                                                ? context.khidma.primary
                                                : Colors.red.shade700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'Pickup time',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: context.khidma.mutedInk,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              const SizedBox(height: 10),
                              _buildPickupTimeChips(),
                              const SizedBox(height: 16),
                              _buildRouteTimeline(),
                              if (_pickup != null && _destination != null)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    onPressed: _swap,
                                    icon: const Icon(
                                      Icons.swap_vert_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Swap'),
                                  ),
                                ),
                            ],
                            if (widget.activeBooking == null) ...[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.fromLTRB(
                                  0,
                                  12,
                                  0,
                                  24,
                                ),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    top: BorderSide(color: Color(0xFFF0E5DC)),
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_isRouteLoading)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        child: SizedBox(
                                          height: 22,
                                          width: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                          ),
                                        ),
                                      )
                                    else if (_routeError != null)
                                      Column(
                                        children: [
                                          _RouteMessage(
                                            message: _routeError!,
                                            isError: true,
                                          ),
                                          TextButton.icon(
                                            onPressed: _updateRoute,
                                            icon: const Icon(Icons.refresh),
                                            label: const Text(
                                              'Retry route estimate',
                                            ),
                                          ),
                                        ],
                                      )
                                    else if (_route != null)
                                      Row(
                                        children: [
                                          _SummaryTile(
                                            icon: Icons.straighten,
                                            label: 'Distance',
                                            value:
                                                '${_route!.distanceKm.toStringAsFixed(1)} km',
                                          ),
                                          const SizedBox(width: 8),
                                          _SummaryTile(
                                            icon: Icons.schedule,
                                            label: 'Time',
                                            value: formatDuration(
                                              _route!.duration,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          _SummaryTile(
                                            icon: Icons.payments_outlined,
                                            label: 'Fare',
                                            value:
                                                'RM ${FareService.estimate(_route!.distanceKm).toStringAsFixed(2)}',
                                            highlight: true,
                                          ),
                                        ],
                                      )
                                    else
                                      const _RouteMessage(
                                        message: 'Select pickup and destination to see an estimate.',
                                      ),
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton.icon(
                                        onPressed:
                                            (_route != null &&
                                                !_isBooking &&
                                                _activeDriverCount > 0)
                                            ? _confirmBooking
                                            : null,
                                        icon: _isBooking
                                            ? SizedBox(
                                                height: 18,
                                                width: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color:
                                                          context.khidma.card,
                                                    ),
                                              )
                                            : const Icon(
                                                Icons.local_taxi_rounded,
                                              ),
                                        label: Text(buttonLabel.toUpperCase()),
                                        style: FilledButton.styleFrom(
                                          backgroundColor:
                                              context.khidma.actionSurface,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 15,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                          ),
                                          textStyle: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: 1.2,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _RouteMessage extends StatelessWidget {
  const _RouteMessage({required this.message, this.isError = false});
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? Colors.red.shade700 : context.khidma.primary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFFE8E6) : context.khidma.softGreen,
        borderRadius: KhidmaLayout.smallRadius,
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.info_outline_rounded : Icons.route_outlined,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: highlight ? 6 : 5,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: highlight ? context.khidma.softGreen : context.khidma.card,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: context.khidma.mutedInk),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      color: context.khidma.mutedInk,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: highlight ? 18 : 15,
                color: highlight ? context.khidma.primary : context.khidma.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeChip extends StatelessWidget {
  const _TimeChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.topLabel,
    this.icon,
  });

  final String label;
  final String? topLabel;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final blue = context.khidma.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 88),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? context.khidma.softGreen : context.khidma.card,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: selected ? blue : const Color(0xFFD9DDDA),
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (topLabel != null)
                Text(
                  topLabel!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: selected ? blue : context.khidma.mutedInk,
                  ),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: context.khidma.ink),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: context.khidma.ink,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TripLocationRow extends StatelessWidget {
  const _TripLocationRow({
    required this.dotColor,
    required this.subtitle,
    required this.name,
    required this.onTap,
  });

  final Color dotColor;
  final String subtitle;
  final String? name;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hasValue = name != null && name!.isNotEmpty;
    return Material(
      color: const Color(0xFFF1F3F6),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: context.khidma.card,
                  shape: BoxShape.circle,
                  border: Border.all(color: dotColor, width: 3),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasValue ? name! : 'Not selected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: hasValue
                            ? context.khidma.ink
                            : context.khidma.mutedInk,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.khidma.mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasValue) ...[
                const SizedBox(width: 8),
                Icon(Icons.my_location_rounded, size: 20, color: dotColor),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String formatDuration(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '--';
  int? totalMin;
  final sec = RegExp(r'^(\d+(?:\.\d+)?)s$').firstMatch(raw.trim());
  if (sec != null) {
    totalMin = (double.parse(sec.group(1)!) / 60).ceil();
  } else {
    final n = RegExp(r'\d+').firstMatch(raw);
    if (n != null && raw.toLowerCase().contains('min')) {
      totalMin = int.parse(n.group(0)!);
    }
  }
  if (totalMin == null) return raw;
  if (totalMin < 1) totalMin = 1;
  if (totalMin < 60) return '$totalMin min';
  final h = totalMin ~/ 60;
  final m = totalMin % 60;
  return m == 0 ? '$h jam' : '$h jam $m min';
}

class _DeliveryMode extends StatefulWidget {
  const _DeliveryMode({super.key});

  @override
  State<_DeliveryMode> createState() => _DeliveryModeState();
}

class _DeliveryModeState extends State<_DeliveryMode> {
  @override
  Widget build(BuildContext context) {
    return const DeliveryRequestPage();
  }
}

class _DeliveryRequestForm extends StatefulWidget {
  const _DeliveryRequestForm();

  @override
  State<_DeliveryRequestForm> createState() => _DeliveryRequestFormState();
}

class _DeliveryRequestFormState extends State<_DeliveryRequestForm> {
  final _routesService = RoutesService();
  final _deliveryService = DeliveryService();
  final _instructionsController = TextEditingController();
  SelectedLocation? _pickup;
  SelectedLocation? _destination;
  String _category = 'food';
  RouteResult? _route;
  int _routeGeneration = 0;
  bool _isRouteLoading = false;
  String? _routeError;
  bool _isSubmitting = false;
  double? _currentLat;
  double? _currentLng;

  static const _categories = [
    {'value': 'food', 'label': 'Food', 'icon': Icons.restaurant_outlined},
    {
      'value': 'essentials',
      'label': 'Essentials',
      'icon': Icons.shopping_cart_outlined,
    },
    {
      'value': 'parcel',
      'label': 'Parcel/Item',
      'icon': Icons.inventory_2_outlined,
    },
    {'value': 'others', 'label': 'Others', 'icon': Icons.more_horiz},
  ];

  @override
  void initState() {
    super.initState();
    _loadCurrentLocationOnce();
  }

  Future<void> _loadCurrentLocationOnce() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever ||
          permission == LocationPermission.denied) {
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
        ),
      );
      if (mounted) {
        setState(() {
          _currentLat = position.latitude;
          _currentLng = position.longitude;
        });
      }
    } catch (_) {}
  }

  Future<void> _setPickup(SelectedLocation location) async {
    setState(() {
      _pickup = location;
      _route = null;
      _routeError = null;
    });
    await _updateRoute();
  }

  Future<void> _setDestination(SelectedLocation location) async {
    setState(() {
      _destination = location;
      _route = null;
      _routeError = null;
    });
    await _updateRoute();
  }

  Future<void> _updateRoute() async {
    final generation = ++_routeGeneration;
    if (_pickup == null || _destination == null) {
      setState(() {
        _route = null;
        _isRouteLoading = false;
      });
      return;
    }
    setState(() => _isRouteLoading = true);
    try {
      final route = await _routesService.computeRoute(
        pickup: _pickup!,
        destination: _destination!,
      );
      if (mounted && generation == _routeGeneration)
        setState(() => _route = route);
    } on RoutesException catch (error) {
      if (mounted && generation == _routeGeneration)
        setState(() => _routeError = error.message);
    } finally {
      if (mounted && generation == _routeGeneration)
        setState(() => _isRouteLoading = false);
    }
  }

  Future<void> _submit() async {
    if (_pickup == null || _destination == null || _route == null) return;
    if (_instructionsController.text.trim().isEmpty) {
      setState(() => _routeError = 'Please enter instructions for the runner.');
      return;
    }
    setState(() {
      _isSubmitting = true;
      _routeError = null;
    });
    try {
      final fare = DeliveryFareService.serviceFee(
        _route!.distanceKm,
        _category,
      );
      final requestId = await _deliveryService.createRequest(
        pickupName: _pickup!.name,
        pickupLat: _pickup!.latitude,
        pickupLng: _pickup!.longitude,
        destinationName: _destination!.name,
        destinationLat: _destination!.latitude,
        destinationLng: _destination!.longitude,
        category: _category,
        instructions: _instructionsController.text.trim(),
        distanceKm: _route!.distanceKm,
        fare: fare,
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DeliveryFindingRunnerPage(requestId: requestId),
        ),
      );
    } on DeliveryException catch (error) {
      if (mounted) AppOverlay.error('Could not submit delivery', error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _instructionsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Request a delivery'),
        const SizedBox(height: 12),
        LocationAutocompleteField(
          label: 'Pickup location',
          icon: Icons.storefront_outlined,
          selectedLocation: _pickup,
          onChanged: () {
            setState(() {
              _pickup = null;
              _route = null;
              _routeError = null;
            });
            _updateRoute();
          },
          onSelected: _setPickup,
          currentLatitude: _currentLat,
          currentLongitude: _currentLng,
        ),
        const SizedBox(height: 12),
        LocationAutocompleteField(
          label: 'Destination',
          icon: Icons.location_on_outlined,
          selectedLocation: _destination,
          onChanged: () {
            setState(() {
              _destination = null;
              _route = null;
              _routeError = null;
            });
            _updateRoute();
          },
          onSelected: _setDestination,
          currentLatitude: _currentLat,
          currentLongitude: _currentLng,
        ),
        const SizedBox(height: 16),
        Text(
          'Category',
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: _categories.map((cat) {
            final isSelected = _category == cat['value'];
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _category = cat['value'] as String),
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? context.khidma.actionSurface
                        : context.khidma.card,
                    borderRadius: KhidmaLayout.smallRadius,
                    border: Border.all(
                      color: isSelected
                          ? context.khidma.primary
                          : const Color(0xFFE6EAE7),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        cat['icon'] as IconData,
                        color: isSelected
                            ? Colors.white
                            : context.khidma.primary,
                        size: 22,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        cat['label'] as String,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isSelected ? Colors.white : context.khidma.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _instructionsController,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Instructions for the runner',
            hintText: 'Example: Buy one chicken nasi lemak from the shop near the main gate, estimated RM6. No sambal.',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 16),
        if (_isRouteLoading)
          const Center(child: CircularProgressIndicator())
        else if (_routeError != null)
          Text(_routeError!, style: const TextStyle(color: Colors.red))
        else if (_route != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.khidma.softGreen,
              borderRadius: KhidmaLayout.smallRadius,
            ),
            child: Text(
              'Distance: ${_route!.distanceKm.toStringAsFixed(1)} km · Estimated service fee: RM ${DeliveryFareService.serviceFee(_route!.distanceKm, _category).toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: (_route != null && !_isSubmitting) ? _submit : null,
            style: FilledButton.styleFrom(
              backgroundColor: context.khidma.actionSurface,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: _isSubmitting
                ? SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.khidma.card,
                    ),
                  )
                : const Text('Submit Delivery Request'),
          ),
        ),
      ],
    );
  }
}

class _DeliveryRunnerView extends StatelessWidget {
  const _DeliveryRunnerView();

  @override
  Widget build(BuildContext context) {
    final deliveryService = DeliveryService();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Available deliveries'),
        const SizedBox(height: 12),
        StreamBuilder<List<DeliveryRequest>>(
          stream: deliveryService.watchAvailableRequests(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final requests = snapshot.data!;
            if (requests.isEmpty) {
              return Text(
                'No delivery requests right now.',
                style: TextStyle(color: context.khidma.mutedInk),
              );
            }
            return Column(
              children: requests
                  .map(
                    (request) => _DeliveryRequestCard(
                      request: request,
                      showAcceptButton: true,
                    ),
                  )
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 24),
        const SectionHeader(title: 'My deliveries'),
        const SizedBox(height: 12),
        StreamBuilder<List<DeliveryRequest>>(
          stream: deliveryService.watchMyAcceptedRequests(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final requests = snapshot.data!;
            if (requests.isEmpty) {
              return Text(
                'No deliveries accepted yet.',
                style: TextStyle(color: context.khidma.mutedInk),
              );
            }
            return Column(
              children: requests
                  .map(
                    (request) => _DeliveryRequestCard(
                      request: request,
                      showAcceptButton: false,
                    ),
                  )
                  .toList(),
            );
          },
        ),
      ],
    );
  }
}

class _DeliveryRequestCard extends StatefulWidget {
  const _DeliveryRequestCard({
    required this.request,
    required this.showAcceptButton,
  });
  final DeliveryRequest request;
  final bool showAcceptButton;

  @override
  State<_DeliveryRequestCard> createState() => _DeliveryRequestCardState();
}

class _DeliveryRequestCardState extends State<_DeliveryRequestCard> {
  final _deliveryService = DeliveryService();
  bool _isAccepting = false;

  Future<void> _accept() async {
    setState(() => _isAccepting = true);
    try {
      await AppOverlay.run(
        'Accepting delivery...',
        () => _deliveryService.acceptRequest(widget.request.id),
      );
      if (mounted)
        AppOverlay.success(
          'Delivery accepted',
          'You have accepted this delivery request.',
        );
    } on DeliveryException catch (error) {
      if (mounted) AppOverlay.error('Could not accept delivery', error.message);
    } finally {
      if (mounted) setState(() => _isAccepting = false);
    }
  }

  String get _categoryLabel {
    switch (widget.request.category) {
      case 'food':
        return 'Food';
      case 'essentials':
        return 'Essentials';
      case 'parcel':
        return 'Parcel/Item';
      default:
        return 'Others';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: context.khidma.card,
        borderRadius: KhidmaLayout.cardRadius,
        boxShadow: KhidmaLayout.cardShadow,
      ),
      child: InkWell(
        borderRadius: KhidmaLayout.cardRadius,
        onTap: widget.showAcceptButton
            ? null
            : () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        DeliveryDetailPage(requestId: widget.request.id),
                  ),
                );
              },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: context.khidma.softGreen,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _categoryLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: context.khidma.primary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'RM ${widget.request.fare.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${widget.request.pickupName} → ${widget.request.destinationName}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                widget.request.runnerSummary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: context.khidma.mutedInk, fontSize: 12),
              ),
              if (widget.showAcceptButton) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _isAccepting ? null : _accept,
                    child: _isAccepting
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Accept'),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 6),
                Text(
                  'Status: ${widget.request.status} · ${widget.request.paymentStatus}',
                  style: TextStyle(
                    fontSize: 11,
                    color: context.khidma.mutedInk,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
