import '../widgets/destination_remark.dart';
import '../widgets/marketplace_ui.dart' show MarketTabs;
import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../models/route_result.dart';
import '../models/campus_pickup_area.dart';
import '../models/selected_location.dart';
import '../services/delivery_service.dart';
import '../services/delivery_fare_service.dart';
import '../widgets/adaptive_amount_row.dart';
import '../services/routes_service.dart';
import '../services/places_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/location_autocomplete_field.dart';
import '../widgets/trip_ui.dart';
import '../widgets/app_overlay.dart';
import 'delivery_finding_runner_page.dart';

class DeliveryRequestPage extends StatefulWidget {
  const DeliveryRequestPage({
    super.key,
    this.initialCategory = 'food',
    this.initialInstructions,
    this.deliveryService,
    this.routesService,
    this.placesService,
  });

  final PlacesService? placesService;
  final DeliveryService? deliveryService;
  final RoutesService? routesService;
  final String initialCategory;
  final String? initialInstructions;

  @override
  State<DeliveryRequestPage> createState() => _DeliveryRequestPageState();
}

class _DeliveryRequestPageState extends State<DeliveryRequestPage> {
  late final _routesService = widget.routesService ?? RoutesService();
  late final _deliveryService = widget.deliveryService ?? DeliveryService();
  late final TextEditingController _instructionsController;
  final _destinationRemarkController = TextEditingController();
  final _foodController = TextEditingController();
  CampusPickupArea? _pickupArea;
  String _pickupScope = 'inside';
  String? _areaError;
  final _budgetController = TextEditingController();
  SelectedLocation? _pickup;
  SelectedLocation? _destination;
  late String _category;
  RouteResult? _route;
  bool _isRouteLoading = false;
  int _routeGeneration = 0;
  String? _routeError;
  bool _isSubmitting = false;
  double? _currentLat;
  double? _currentLng;

  static const _maxChars = 300;

  static const _categories = [
    {
      'value': 'food',
      'label': 'Food',
      'sub': 'Runner buys it for you',
      'icon': Icons.restaurant_rounded,
    },
    {
      'value': 'essentials',
      'label': 'Essentials',
      'sub': 'Groceries and daily needs',
      'icon': Icons.shopping_basket_rounded,
    },
    {
      'value': 'parcel',
      'label': 'Parcel',
      'sub': 'Pick up and drop off',
      'icon': Icons.inventory_2_rounded,
    },
    {
      'value': 'others',
      'label': 'Others',
      'sub': 'Any other errand',
      'icon': Icons.bolt_rounded,
    },
  ];

  static const _hints = {
    'food': ['No spicy', 'Pack separately', 'Call when you arrive'],
    'essentials': [
      'Check expiry date',
      'Pick the cheaper one',
      'Call when you arrive',
    ],
    'parcel': ['Handle with care', 'Leave at the door', 'Call when you arrive'],
    'others': ['Leave at the door', 'Call when you arrive'],
  };

  static const _placeholders = {
    'food': 'Example: Buy 1 chicken nasi lemak at Kedai Mak Cik near the main gate, about RM6.',
    'essentials':
        'Example: Buy soap and a toothbrush at the block C mini market.',
    'parcel': 'Example: Collect my parcel at the post office and bring it to my room.',
    'others': 'Describe what the runner needs to do.',
  };

  bool get _needsBudget => DeliveryService.requiresPurchase(_category);
  double? get _budget => double.tryParse(_budgetController.text.trim());

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    _instructionsController = TextEditingController(
      text: widget.initialInstructions ?? '',
    )..addListener(() => setState(() {}));
    _budgetController.addListener(() => setState(() {}));
    _foodController.addListener(() => setState(() {}));
    _loadPickupArea();
    _loadCurrentLocationOnce();
  }

  List<String> get _foodItems => _foodController.text
      .split('\n')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toSet()
      .toList();

  Future<void> _loadPickupArea() async {
    try {
      final area = await _deliveryService.pickupArea();
      if (mounted) {
        setState(() {
          _pickupArea = area;
          _areaError = area == null
              ? 'Campus pickup area is not configured yet.'
              : null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _areaError = 'Unable to load the campus pickup area.');
      }
    }
  }

  void _changePickupScope(String scope) {
    setState(() {
      _pickupScope = scope;
      _pickup = null;
      _route = null;
      _routeError = null;
      _isRouteLoading = false;
      _routeGeneration++;
    });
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
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 10),
          ),
        );
      } catch (_) {
        position = await Geolocator.getLastKnownPosition();
      }
      if (position == null) return;
      if (mounted) {
        setState(() {
          _currentLat = position!.latitude;
          _currentLng = position.longitude;
        });
      }
    } catch (_) {}
  }

  Future<void> _setPickup(SelectedLocation location) async {
    if (_pickupArea?.accepts(location, _pickupScope) != true) {
      setState(
        () => _routeError =
            'Choose a pickup location ${_pickupScope == 'inside' ? 'inside' : 'outside'} campus.',
      );
      return;
    }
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
    if (_destination == null ||
        _pickupArea?.accepts(_destination!, _pickupScope) != true) {
      setState(
        () => _routeError = 'The destination is outside the selected pickup area. Change the pickup area before swapping.',
      );
      return;
    }
    setState(() {
      final p = _pickup;
      _pickup = _destination;
      _destination = p;
      _route = null;
      _routeError = null;
    });
    await _updateRoute();
  }

  Future<void> _updateRoute() async {
    final generation = ++_routeGeneration;
    if (_pickup == null || _destination == null) {
      setState(() => _isRouteLoading = false);
      return;
    }
    setState(() => _isRouteLoading = true);
    try {
      final route = await _routesService.computeRoute(
        pickup: _pickup!,
        destination: _destination!,
      );
      if (mounted && generation == _routeGeneration) {
        setState(() => _route = route);
      }
    } on RoutesException catch (error) {
      if (mounted && generation == _routeGeneration) {
        setState(() => _routeError = error.message);
      }
    } finally {
      if (mounted && generation == _routeGeneration) {
        setState(() => _isRouteLoading = false);
      }
    }
  }

  void _addHint(String hint) {
    final current = _instructionsController.text.trim();
    final base = current.endsWith('.')
        ? current.substring(0, current.length - 1)
        : current;
    final next = base.isEmpty ? hint : '$base. $hint';
    if (next.length > _maxChars) return;
    _instructionsController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  Future<void> _submit() async {
    if (_isSubmitting || _isRouteLoading) return;
    if (_pickup == null || _destination == null || _route == null) return;
    if (_category == 'food'
        ? _foodItems.isEmpty ||
              _foodItems.length > 20 ||
              _foodItems.any((s) => s.length > 80)
        : _instructionsController.text.trim().isEmpty) {
      setState(
        () => _routeError = 'Add food items (up to 20, 80 characters each) or instructions for the runner.',
      );
      return;
    }
    if (_pickupArea?.accepts(_pickup!, _pickupScope) != true) return;
    if (_needsBudget &&
        (_budget == null || !_budget!.isFinite || _budget! <= 0)) {
      setState(() => _routeError = 'Enter your maximum item budget.');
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
      final requestId = await AppOverlay.run('Sending delivery request...', () {
        return _deliveryService.createRequest(
          pickupName: _pickup!.name,
          pickupLat: _pickup!.latitude,
          pickupLng: _pickup!.longitude,
          destinationName: _destination!.name,
          destinationRemark: _destinationRemarkController.text,
          destinationLat: _destination!.latitude,
          destinationLng: _destination!.longitude,
          category: _category,
          pickupScope: _pickupScope,
          pickupPlaceId: _pickup!.placeId,
          foodItems: _category == 'food' ? _foodItems : const [],
          instructions: _instructionsController.text.trim(),
          distanceKm: _route!.distanceKm,
          fare: fare,
          itemBudget: _needsBudget ? _budget : null,
        );
      });
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DeliveryFindingRunnerPage(
            requestId: requestId,
            deliveryService: _deliveryService,
          ),
        ),
      );
    } on DeliveryException catch (error) {
      if (mounted) {
        await AppOverlay.error('Unable to send request', error.message);
      }
    } catch (_) {
      if (mounted)
        await AppOverlay.error(
          'Unable to send request',
          'Check your connection and try again. Your details are still here.',
        );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _instructionsController.dispose();
    _budgetController.dispose();
    _foodController.dispose();
    _destinationRemarkController.dispose();
    super.dispose();
  }

  // ---------- UI helpers ----------
  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    padding: KhidmaLayout.cardPadding,
    decoration: BoxDecoration(
      color: context.khidma.card,
      borderRadius: KhidmaLayout.cardRadius,
      border: Border.all(color: context.khidma.softGreen),
    ),
    child: child,
  );

  Widget _stepHeader(int n, String title, [String? sub]) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.khidma.actionSurface,
            shape: BoxShape.circle,
          ),
          child: Text(
            '$n',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  color: context.khidma.ink,
                ),
              ),
              if (sub != null)
                Text(
                  sub,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: context.khidma.mutedInk,
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _categoryGrid() => LayoutBuilder(
    builder: (context, constraints) {
      final columns =
          MediaQuery.textScalerOf(context).scale(14) > 20 ||
              constraints.maxWidth < 260
          ? 1
          : 2;
      final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final category in _categories)
            SizedBox(
              width: width,
              child: Semantics(
                button: true,
                selected: _category == category['value'],
                child: Material(
                  color: _category == category['value']
                      ? context.khidma.softGreen
                      : context.khidma.background,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => setState(() {
                      _category = category['value'] as String;
                      _routeError = null;
                    }),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                category['icon'] as IconData,
                                size: 22,
                                color: context.khidma.accent,
                              ),
                              const Spacer(),
                              if (_category == category['value'])
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 18,
                                  color: context.khidma.accent,
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            category['label'] as String,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            category['sub'] as String,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.4,
                              color: context.khidma.mutedInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  InputDecoration _fieldDecoration({
    required String label,
    String? hint,
    String? helper,
    String? prefix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintMaxLines: 3,
      helperText: helper,
      helperMaxLines: 4,
      prefixText: prefix,
      alignLabelWithHint: true,
      filled: true,
      fillColor: context.khidma.background,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: context.khidma.primary, width: 1.5),
      ),
    );
  }

  Widget _locations() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LocationAutocompleteField(
        key: ValueKey(_pickupScope),
        placesService: widget.placesService,
        label: 'Pickup location',
        enabled: _pickupArea != null,
        onChanged: () => setState(() {
          _pickup = null;
          _route = null;
          _routeGeneration++;
          _isRouteLoading = false;
        }),
        locationFilter: (location) =>
            _pickupArea?.accepts(location, _pickupScope) == true,
        searchLatitude: _pickupArea?.latitude,
        searchLongitude: _pickupArea?.longitude,
        icon: Icons.storefront_outlined,
        selectedLocation: _pickup,
        onSelected: _setPickup,
        currentLatitude: _currentLat,
        currentLongitude: _currentLng,
      ),
      if (_pickup != null && _destination != null)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _swap,
            icon: const Icon(Icons.swap_vert_rounded, size: 18),
            label: const Text('Swap locations'),
          ),
        )
      else
        const SizedBox(height: 16),
      LocationAutocompleteField(
        placesService: widget.placesService,
        label: 'Drop-off location',
        onChanged: () => setState(() {
          _destination = null;
          _route = null;
          _routeGeneration++;
          _isRouteLoading = false;
        }),
        icon: Icons.location_on_outlined,
        selectedLocation: _destination,
        onSelected: _setDestination,
        currentLatitude: _currentLat,
        currentLongitude: _currentLng,
      ),
      const SizedBox(height: 16),
      DestinationRemarkField(controller: _destinationRemarkController),
    ],
  );

  Widget _dashedDivider() {
    return LayoutBuilder(
      builder: (context, c) {
        final count = (c.maxWidth / 8).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => Container(
              width: 4,
              height: 1.5,
              color: const Color(0xFFE0D3C8),
            ),
          ),
        );
      },
    );
  }

  Widget _receiptRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: AdaptiveAmountRow(
        label: label,
        amount: value,
        labelStyle: TextStyle(
          color: bold ? context.khidma.ink : context.khidma.mutedInk,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
        ),
        amountStyle: TextStyle(
          fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
          fontSize: bold ? 20 : 14.5,
          color: context.khidma.ink,
        ),
      ),
    );
  }

  Widget _receipt() {
    final deliveryFee = DeliveryFareService.deliveryFee(_route!.distanceKm);
    final assistanceFee = DeliveryFareService.assistanceFee(_category);
    final serviceFee = DeliveryFareService.serviceFee(
      _route!.distanceKm,
      _category,
    );
    final budget = _needsBudget ? _budget : null;
    final estimatedMaximum = serviceFee + (budget ?? 0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.khidma.softGreen,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          _receiptRow(
            'Distance',
            '${_route!.distanceKm.toStringAsFixed(1)} km',
          ),
          _receiptRow('Delivery fee', 'RM ${deliveryFee.toStringAsFixed(2)}'),
          if (assistanceFee > 0)
            _receiptRow(
              'Shopping assistance',
              'RM ${assistanceFee.toStringAsFixed(2)}',
            ),
          const SizedBox(height: 6),
          _dashedDivider(),
          const SizedBox(height: 6),
          _receiptRow(
            'Service fee',
            'RM ${serviceFee.toStringAsFixed(2)}',
            bold: true,
          ),
          if (_needsBudget) ...[
            const SizedBox(height: 8),
            _receiptRow(
              'Item budget (maximum)',
              budget == null ? 'RM --' : 'RM ${budget.toStringAsFixed(2)}',
            ),
            _receiptRow(
              'Estimated total (maximum)',
              'RM ${estimatedMaximum.toStringAsFixed(2)}',
              bold: true,
            ),
            const SizedBox(height: 8),
            Text(
              'The item budget is not charged upfront. You will pay for the actual items based on the runner\'s receipt.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: context.khidma.mutedInk),
            ),
          ],
        ],
      ),
    );
  }

  Widget _howItWorks() {
    final steps = _needsBudget
        ? const [
            (Icons.shopping_bag_outlined, 'Runner buys', 'With receipt'),
            (Icons.verified_outlined, 'You approve', 'If over budget'),
            (Icons.payments_outlined, 'You pay', 'On delivery'),
          ]
        : const [
            (Icons.inventory_2_outlined, 'Runner picks up', 'At pickup point'),
            (Icons.route_outlined, 'On the way', 'Live updates'),
            (Icons.payments_outlined, 'You pay', 'On delivery'),
          ];
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: Container(
        key: ValueKey(_needsBudget),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: context.khidma.softGreen,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            for (final s in steps)
              Expanded(
                child: Column(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: context.khidma.card,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(s.$1, size: 19, color: context.khidma.accent),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.$2,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: context.khidma.ink,
                      ),
                    ),
                    Text(
                      s.$3,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: context.khidma.mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (AppModeService.currentMode == AppMode.driver) {
      return const ModeRestrictedPage(requiredMode: AppMode.normal);
    }
    final hasInstructions = _category == 'food'
        ? _foodItems.isNotEmpty &&
              _foodItems.length <= 20 &&
              _foodItems.every((s) => s.length <= 80)
        : _instructionsController.text.trim().isNotEmpty;
    final hasLocations = _pickup != null && _destination != null;
    final budgetOk =
        !_needsBudget || (_budget != null && _budget!.isFinite && _budget! > 0);
    final canSubmit =
        _route != null &&
        hasInstructions &&
        budgetOk &&
        !_isSubmitting &&
        !_isRouteLoading;

    final buttonLabel = !hasLocations
        ? 'Select locations first'
        : _isRouteLoading
        ? 'Calculating...'
        : _route == null
        ? 'Route not available'
        : !hasInstructions
        ? (_category == 'food' ? 'Add food items' : 'Add instructions')
        : !budgetOk
        ? 'Enter item budget'
        : 'Send request';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ===== 1. Locations =====
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _stepHeader(
                1,
                'Delivery route',
                'Choose where the runner collects and drops off.',
              ),
              MarketTabs<String>(
                segments: const [
                  ButtonSegment(
                    value: 'inside',
                    label: Text('Inside Campus'),
                    icon: Icon(Icons.school_outlined),
                  ),
                  ButtonSegment(
                    value: 'outside',
                    label: Text('Outside Campus'),
                    icon: Icon(Icons.public),
                  ),
                ],
                selected: _pickupScope,
                onChanged: _changePickupScope,
              ),
              const SizedBox(height: 12),
              if (_areaError != null) ...[
                Text(
                  _areaError!,
                  style: TextStyle(color: context.khidma.mutedInk),
                ),
                TextButton(
                  onPressed: _loadPickupArea,
                  child: const Text('Retry'),
                ),
              ] else
                Text(
                  _pickupArea == null
                      ? 'Loading campus area…'
                      : '${_pickupArea!.name} · Select a suggested location to confirm pickup.',
                  style: TextStyle(color: context.khidma.mutedInk),
                ),
              const SizedBox(height: 16),
              _locations(),
            ],
          ),
        ),
        const SizedBox(height: KhidmaLayout.itemGap),

        // ===== 2. What do you need =====
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _stepHeader(
                2,
                'What do you need?',
                'Tell the runner what to collect or buy.',
              ),
              _categoryGrid(),
              const SizedBox(height: 16),
              if (_category == 'food') ...[
                TextField(
                  controller: _foodController,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 1600,
                  decoration: _fieldDecoration(
                    label: 'Food items',
                    hint: 'Chicken rice\nIced tea',
                    helper: 'One name per line. Add quantities and preferences below.',
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _instructionsController,
                maxLines: 4,
                minLines: 3,
                maxLength: _maxChars,
                textInputAction: TextInputAction.newline,
                decoration: _fieldDecoration(
                  label: _category == 'food'
                      ? 'Additional instructions (optional)'
                      : 'Instructions for the runner',
                  hint: _category == 'food'
                      ? '2 chicken rice, 1 iced tea. Less spicy, please.'
                      : _placeholders[_category],
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                child: _needsBudget
                    ? Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 8),
                        child: TextField(
                          controller: _budgetController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: _fieldDecoration(
                            label: 'Maximum item budget',
                            helper: 'The runner needs your approval if the items cost more.',
                            prefix: 'RM ',
                          ),
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: (_hints[_category] ?? const <String>[])
                    .map(
                      (h) => ActionChip(
                        label: Text(
                          h,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        avatar: const Icon(Icons.add, size: 14),
                        backgroundColor: context.khidma.softGreen,
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        onPressed: () => _addHint(h),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: KhidmaLayout.itemGap),

        // ===== 3. Summary =====
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _stepHeader(3, 'Summary', 'Review before you send'),
              if (_isRouteLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_routeError != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFE8E6),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: Colors.red.shade700,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _routeError!,
                          style: TextStyle(color: Colors.red.shade700),
                        ),
                      ),
                    ],
                  ),
                )
              else if (_route != null)
                _receipt()
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.khidma.softGreen,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.route_outlined, color: context.khidma.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Select pickup and destination to see the distance and fee.',
                          style: TextStyle(color: context.khidma.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: KhidmaLayout.itemGap),
              _howItWorks(),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: canSubmit ? _submit : null,
                  icon: _isSubmitting
                      ? SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.khidma.card,
                          ),
                        )
                      : const Icon(Icons.delivery_dining_rounded),
                  label: Text(_isSubmitting ? 'Sending…' : buttonLabel),
                  style: FilledButton.styleFrom(
                    backgroundColor: context.khidma.actionSurface,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: KhidmaLayout.smallRadius,
                    ),
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
