import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';
import '../widgets/radar_public_place_fields.dart';
import '../services/radar_publication_service.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/carpool_ride.dart';
import '../models/selected_location.dart';
import '../services/carpool_service.dart';
import '../services/fare_service.dart';
import '../services/routes_service.dart';
import '../widgets/carpool_fare_card.dart';
import '../widgets/khidma_design.dart';
import '../widgets/app_overlay.dart';
import '../widgets/location_autocomplete_field.dart';

class EditCarpoolRidePage extends StatefulWidget {
  const EditCarpoolRidePage({super.key, required this.ride});

  final CarpoolRide ride;

  @override
  State<EditCarpoolRidePage> createState() => _EditCarpoolRidePageState();
}

class _EditCarpoolRidePageState extends State<EditCarpoolRidePage> {
  final _carpoolService = CarpoolService();
  final _routesService = RoutesService();
  late final TextEditingController _seatsController;
  late final TextEditingController _notesController;

  SelectedLocation? _pickup;
  SelectedLocation? _destination;
  late DateTime _departureAt;
  bool _locationChanged = false;
  double? _distanceKm; // hanya ada bila lokasi diubah
  bool _routeLoading = false;
  int _routeRequest = 0;
  String? _routeError;
  bool _isSubmitting = false;
  String? _error;
  String? _radarPickup;
  bool _resolvingPickup = false;

  @override
  void initState() {
    super.initState();
    _pickup = SelectedLocation(
      placeId: 'existing_pickup',
      name: widget.ride.pickupName,
      address: '',
      latitude: widget.ride.pickupLat,
      longitude: widget.ride.pickupLng,
    );
    _destination = SelectedLocation(
      placeId: 'existing_destination',
      name: widget.ride.destinationName,
      address: '',
      latitude: widget.ride.destinationLat,
      longitude: widget.ride.destinationLng,
    );
    _radarPickup = widget.ride.radarPickupPlaceId;
    if (_radarPickup != null && !_notesOnly) {
      _pickup = null;
      _resolvingPickup = true;
      _resolvePublicPickup();
    }
    _departureAt = widget.ride.departureAt.toLocal();
    _seatsController = TextEditingController(
      text: widget.ride.totalSeats.toString(),
    )..addListener(() => setState(() {}));
    _notesController = TextEditingController(text: widget.ride.notes ?? '');
  }

  bool get _notesOnly =>
      widget.ride.seatsRemaining != widget.ride.totalSeats ||
      widget.ride.status == 'full';

  int get _seats => int.tryParse(_seatsController.text.trim()) ?? 0;

  double get _oldTotal => widget.ride.pricePerSeat * widget.ride.totalSeats;

  bool _hasCoords(SelectedLocation? l) =>
      l != null && !(l.latitude == 0 && l.longitude == 0);

  Future<void> _resolvePublicPickup() async {
    try {
      final places = await RadarPublicationService().places();
      final place = places.where((p) => p.placeId == _radarPickup).firstOrNull;
      if (!mounted) return;
      if (place == null) {
        setState(() => _routeError = 'Select an available public pickup.');
        return;
      }
      _selectPublicPickup(place);
    } catch (_) {
      if (mounted) {
        setState(
          () => _routeError = 'Select the public pickup again to continue.',
        );
      }
    } finally {
      if (mounted) setState(() => _resolvingPickup = false);
    }
  }

  void _selectPublicPickup(RadarPublicPlace place) {
    setState(() {
      _pickup = SelectedLocation(
        placeId: place.placeId,
        name: place.name,
        address: place.name,
        latitude: place.latitude,
        longitude: place.longitude,
      );
      _locationChanged = true;
      _resolvingPickup = false;
    });
    _updateRoute();
  }

  Future<void> _updateRoute() async {
    final request = ++_routeRequest;
    if (!_hasCoords(_pickup) || !_hasCoords(_destination)) {
      setState(() {
        _distanceKm = null;
        _routeLoading = false;
        _routeError =
            'Please select both pickup and destination again to recalculate the fare.';
      });
      return;
    }
    setState(() {
      _routeLoading = true;
      _routeError = null;
      _distanceKm = null;
    });
    try {
      final r = await _routesService.computeRoute(
        pickup: _pickup!,
        destination: _destination!,
      );
      if (mounted && request == _routeRequest) {
        setState(() => _distanceKm = r.distanceKm);
      }
    } on RoutesException catch (e) {
      if (mounted && request == _routeRequest) {
        setState(() => _routeError = e.message);
      }
    } finally {
      if (mounted && request == _routeRequest) {
        setState(() => _routeLoading = false);
      }
    }
  }

  double? get _total {
    if (_locationChanged) {
      return _distanceKm == null
          ? null
          : FareService.carpoolTotal(_distanceKm!);
    }
    return _oldTotal;
  }

  double? _perSeat(int seats) {
    if (seats <= 0) return null;
    if (_locationChanged) {
      return _distanceKm == null
          ? null
          : FareService.carpoolPerSeat(_distanceKm!, seats);
    }
    if (seats == widget.ride.totalSeats) return widget.ride.pricePerSeat;
    return double.parse((_oldTotal / seats).toStringAsFixed(2));
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final lastDate = now.add(const Duration(days: 30));
    final initialDate = _departureAt.isBefore(now)
        ? now
        : (_departureAt.isAfter(lastDate) ? lastDate : _departureAt);
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: now,
      lastDate: lastDate,
    );
    if (pickedDate == null || !mounted) return;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_departureAt),
    );
    if (pickedTime == null || !mounted) return;
    setState(() {
      _departureAt = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  String get _formattedDateTime {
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
    final hour12 = _departureAt.hour % 12 == 0 ? 12 : _departureAt.hour % 12;
    final period = _departureAt.hour >= 12 ? 'PM' : 'AM';
    final minute = _departureAt.minute.toString().padLeft(2, '0');
    return '${_departureAt.day} ${months[_departureAt.month - 1]} · $hour12:$minute $period';
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final seats = _seats;
    final perSeat = _perSeat(seats);
    final notesOnly = _notesOnly;
    if (!notesOnly && !_departureAt.isAfter(DateTime.now())) {
      setState(() => _error = 'Choose a departure time in the future.');
      return;
    }
    if (!notesOnly &&
        (!_hasCoords(_pickup) ||
            !_hasCoords(_destination) ||
            seats <= 0 ||
            perSeat == null ||
            _routeLoading)) {
      setState(
        () => _error = 'Please complete all fields and wait for the fare.',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      if (notesOnly) {
        await _carpoolService.updateRideNotes(
          widget.ride.id,
          _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
        );
      } else {
        if (perSeat == null) {
          setState(() => _error = 'Please wait for the fare.');
          return;
        }
        await _carpoolService.updateRide(
          rideId: widget.ride.id,
          radarPickupPlaceId: _radarPickup,
          expectedTotalSeats: widget.ride.totalSeats,
          pickupName: _pickup!.name,
          pickupLat: _pickup!.latitude,
          pickupLng: _pickup!.longitude,
          destinationName: _destination!.name,
          destinationLat: _destination!.latitude,
          destinationLng: _destination!.longitude,
          departureAt: _departureAt,
          totalSeats: seats,
          pricePerSeat: perSeat,
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
        );
      }
      if (mounted) {
        await AppOverlay.success(
          'Ride updated',
          'Your carpool ride details have been saved.',
        );
        if (mounted) Navigator.pop(context);
      }
    } on CarpoolException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Unable to save your ride. Please try again.');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _seatsController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppModeService.currentMode != AppMode.driver) {
      return const ModeRestrictedPage(requiredMode: AppMode.driver);
    }
    final seats = _seats;
    final perSeat = _perSeat(seats);
    final canSave =
        !_isSubmitting &&
        !_resolvingPickup &&
        (_notesOnly ||
            (!_routeLoading &&
                seats > 0 &&
                perSeat != null &&
                _hasCoords(_pickup) &&
                _hasCoords(_destination)));

    return Scaffold(
      appBar: AppBar(actions: const [], title: const Text('Edit Ride')),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_notesOnly)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                  'Passengers have joined. Only notes can be edited.',
                ),
              ),
            if (!_notesOnly) ...[
              if (_radarPickup != null)
                RadarPublicPlaceFields(
                  carpool: true,
                  pickupId: _radarPickup,
                  onChanged: (id) => setState(() => _radarPickup = id),
                  onPlaceSelected: _selectPublicPickup,
                )
              else
                LocationAutocompleteField(
                  label: 'Pickup location',
                  icon: Icons.my_location_rounded,
                  selectedLocation: _pickup,
                  onChanged: () {
                    setState(() {
                      _pickup = null;
                      _locationChanged = true;
                    });
                    _updateRoute();
                  },
                  onSelected: (l) {
                    setState(() {
                      _pickup = l;
                      _locationChanged = true;
                    });
                    _updateRoute();
                  },
                ),
              const SizedBox(height: 12),
              LocationAutocompleteField(
                label: 'Destination',
                icon: Icons.location_on_outlined,
                selectedLocation: _destination,
                onChanged: () {
                  setState(() {
                    _destination = null;
                    _locationChanged = true;
                  });
                  _updateRoute();
                },
                onSelected: (l) {
                  setState(() {
                    _destination = l;
                    _locationChanged = true;
                  });
                  _updateRoute();
                },
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _pickDateTime,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.khidma.card,
                    borderRadius: KhidmaLayout.smallRadius,
                    border: Border.all(color: const Color(0xFFE6EAE7)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        color: context.khidma.primary,
                      ),
                      const SizedBox(width: 10),
                      Text('Departure: $_formattedDateTime'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: _seatsController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Total seats',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 15),
              CarpoolFareCard(
                total: _total,
                perSeat: perSeat,
                seats: seats,
                loading: _routeLoading,
                error: _routeError,
              ),
              const SizedBox(height: 15),
            ],
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: canSave ? _submit : null,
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
                    : const Text('Save Changes'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
