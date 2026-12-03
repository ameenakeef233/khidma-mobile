import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/selected_location.dart';
import '../services/carpool_service.dart';
import '../services/fare_service.dart';
import '../services/routes_service.dart';
import '../widgets/carpool_fare_card.dart';
import '../widgets/khidma_design.dart';
import '../widgets/app_overlay.dart';
import '../widgets/location_autocomplete_field.dart';
import 'carpool_ride_detail_page.dart';

class PostCarpoolRidePage extends StatefulWidget {
  const PostCarpoolRidePage({super.key});

  @override
  State<PostCarpoolRidePage> createState() => _PostCarpoolRidePageState();
}

class _PostCarpoolRidePageState extends State<PostCarpoolRidePage> {
  final _carpoolService = CarpoolService();
  final _routesService = RoutesService();
  final _seatsController = TextEditingController(text: '3');
  final _notesController = TextEditingController();

  SelectedLocation? _pickup;
  SelectedLocation? _destination;
  DateTime _departureAt = DateTime.now().add(const Duration(hours: 1));
  double? _distanceKm;
  bool _routeLoading = false;
  String? _routeError;
  bool _isSubmitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _seatsController.addListener(() => setState(() {}));
  }

  int get _seats => int.tryParse(_seatsController.text.trim()) ?? 0;

  Future<void> _updateRoute() async {
    if (_pickup == null || _destination == null) return;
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
      if (mounted) setState(() => _distanceKm = r.distanceKm);
    } on RoutesException catch (e) {
      if (mounted) setState(() => _routeError = e.message);
    } finally {
      if (mounted) setState(() => _routeLoading = false);
    }
  }

  Future<void> _pickDateTime() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _departureAt,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (pickedDate == null || !mounted) return;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_departureAt),
    );
    if (pickedTime == null) return;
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
      'Mac',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Ogo',
      'Sep',
      'Okt',
      'Nov',
      'Dis',
    ];
    final hour12 = _departureAt.hour % 12 == 0 ? 12 : _departureAt.hour % 12;
    final period = _departureAt.hour >= 12 ? 'PM' : 'AM';
    final minute = _departureAt.minute.toString().padLeft(2, '0');
    return '${_departureAt.day} ${months[_departureAt.month - 1]} · $hour12:$minute $period';
  }

  Future<void> _submit() async {
    final seats = _seats;
    if (_pickup == null ||
        _destination == null ||
        seats <= 0 ||
        _distanceKm == null) {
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
      final rideId = await _carpoolService.createRide(
        pickupName: _pickup!.name,
        pickupLat: _pickup!.latitude,
        pickupLng: _pickup!.longitude,
        destinationName: _destination!.name,
        destinationLat: _destination!.latitude,
        destinationLng: _destination!.longitude,
        departureAt: _departureAt,
        totalSeats: seats,
        pricePerSeat: FareService.carpoolPerSeat(_distanceKm!, seats),
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
      );
      if (mounted) {
        await AppOverlay.success(
          'Ride published',
          'Your carpool ride is now available.',
        );
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => CarpoolRideDetailPage(rideId: rideId),
            ),
          );
        }
      }
    } on CarpoolException catch (error) {
      if (mounted) setState(() => _error = error.message);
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
    final seats = _seats;
    final total = _distanceKm == null
        ? null
        : FareService.carpoolTotal(_distanceKm!);
    final perSeat = (_distanceKm == null || seats <= 0)
        ? null
        : FareService.carpoolPerSeat(_distanceKm!, seats);

    return Scaffold(
      appBar: AppBar(title: const Text('Post a Ride')),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LocationAutocompleteField(
              label: 'Pickup location',
              icon: Icons.my_location_rounded,
              selectedLocation: _pickup,
              onSelected: (l) {
                setState(() => _pickup = l);
                _updateRoute();
              },
            ),
            const SizedBox(height: 12),
            LocationAutocompleteField(
              label: 'Destination',
              icon: Icons.location_on_outlined,
              selectedLocation: _destination,
              onSelected: (l) {
                setState(() => _destination = l);
                _updateRoute();
              },
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickDateTime,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: KhidmaColors.card,
                  borderRadius: KhidmaLayout.smallRadius,
                  border: Border.all(color: const Color(0xFFE6EAE7)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      color: KhidmaColors.primary,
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
                labelText: 'Seats available',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 15),
            CarpoolFareCard(
              total: total,
              perSeat: perSeat,
              seats: seats,
              loading: _routeLoading,
              error: _routeError,
            ),
            const SizedBox(height: 15),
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
                onPressed: (_isSubmitting || _distanceKm == null || seats <= 0)
                    ? null
                    : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: KhidmaColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Post Ride'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
