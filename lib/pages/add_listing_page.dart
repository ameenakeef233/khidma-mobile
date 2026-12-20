import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import '../widgets/listing_photos.dart';
import 'package:flutter/services.dart';

import '../services/marketplace_service.dart';
import '../services/campus_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/app_overlay.dart';
import '../widgets/marketplace_ui.dart';

import 'package:geolocator/geolocator.dart';

import '../models/selected_location.dart';
import '../widgets/location_autocomplete_field.dart';

class AddListingPage extends StatefulWidget {
  const AddListingPage({super.key});

  @override
  State<AddListingPage> createState() => _AddListingPageState();
}

class _AddListingPageState extends State<AddListingPage> {
  final _marketplaceService = MarketplaceService();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController();
  List<File> _imageFiles = [];
  bool _isSubmitting = false;
  String? _error;
  String? _category;
  bool _showOnRadar = CampusService.enabled;
  String? _condition;
  String _fulfillmentMethod = 'khidma';
  String _dealMethod = 'meetup';
  final _meetupInfoController = TextEditingController();
  SelectedLocation? _pickupLocation;
  double? _currentLat;
  double? _currentLng;

  @override
  void initState() {
    super.initState();
    _loadCurrentLocation();
  }

  Future<void> _loadCurrentLocation() async {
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

  static const _categories = [
    {'value': 'electronics', 'label': 'Electronics'},
    {'value': 'books', 'label': 'Books & Notes'},
    {'value': 'fashion', 'label': 'Fashion'},
    {'value': 'furniture', 'label': 'Furniture & Home'},
    {'value': 'sports', 'label': 'Sports & Outdoor'},
    {'value': 'others', 'label': 'Others'},
  ];

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final name = _nameController.text.trim();
    final priceText = _priceController.text.trim();
    final price = double.tryParse(priceText);

    if (name.isEmpty || price == null || !price.isFinite || price < 0) {
      setState(() => _error = 'Please enter a valid item name and price.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      if (_condition == null || _pickupLocation == null) {
        setState(() => _error = 'Select the item condition and item location.');
        return;
      }
      await _marketplaceService.createListing(
        radarLocationPublic: _showOnRadar,
        condition: _condition!,
        fulfillmentMethod: _dealMethod == 'delivery'
            ? _fulfillmentMethod
            : null,
        name: name,
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        price: price,
        location: _pickupLocation!.name,
        category: _category,
        dealMethod: _dealMethod,
        meetupInfo: _dealMethod == 'meetup'
            ? _meetupInfoController.text.trim()
            : null,
        pickupName: _pickupLocation!.name,
        pickupLat: _pickupLocation!.latitude,
        pickupLng: _pickupLocation!.longitude,
        imageFiles: _imageFiles,
      );
      if (mounted) {
        await AppOverlay.success(
          'Listing published',
          _showOnRadar
              ? 'Your item is available in Marketplace and Live Radar at its item location.'
              : 'Your item is available without a public map location.',
        );
        if (mounted) Navigator.pop(context);
      }
    } on MarketplaceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted)
        setState(
          () => _error = 'Unable to publish your listing. Please try again.',
        );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _meetupInfoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppModeService.currentMode == AppMode.driver)
      return const ModeRestrictedPage(requiredMode: AppMode.normal);
    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('Add Listing')),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 18),
            ListingPhotoPicker(
              files: _imageFiles,
              enabled: !_isSubmitting,
              onChanged: (urls, files) => setState(() => _imageFiles = files),
            ),
            const SizedBox(height: 18),
            MarketSection(
              title: 'Item details',
              children: [
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Item name',
                    prefixIcon: Icon(Icons.shopping_bag_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                ListingConditionField(
                  value: _condition,
                  onChanged: (v) => setState(() => _condition = v),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _descriptionController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                    hintText:
                        'Condition, size and anything a buyer should know.',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _priceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp(r'^\d*\.?\d{0,2}'),
                    ),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Price (RM)',
                    prefixIcon: Icon(Icons.payments_outlined),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Category',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final cat in _categories)
                      ChoiceChip(
                        label: Text(cat['label']!),
                        selected: _category == cat['value'],
                        onSelected: (_) =>
                            setState(() => _category = cat['value']),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),
            MarketSection(
              title: 'Arrange the handover',
              children: [
                ListingDealSelector(
                  value: _dealMethod,
                  onChanged: (v) => setState(() => _dealMethod = v),
                  deliveryDetails: ListingFulfillmentField(
                    value: _fulfillmentMethod,
                    onChanged: (v) => setState(() => _fulfillmentMethod = v),
                  ),
                  meetupDetails: TextField(
                    controller: _meetupInfoController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Meetup details',
                      hintText: 'A convenient place and time to meet.',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                LocationAutocompleteField(
                  label: 'Item location *',
                  icon: Icons.location_on_outlined,
                  currentLatitude: _currentLat,
                  currentLongitude: _currentLng,
                  selectedLocation: _pickupLocation,
                  enabled: !_isSubmitting,
                  onSelected: (v) => setState(() => _pickupLocation = v),
                  onChanged: () => setState(() => _pickupLocation = null),
                ),
              ],
            ),
            if (CampusService.enabled) ...[
              const SizedBox(height: 18),
              MarketSection(
                title: 'Campus visibility',
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Show item location on Live Radar'),
                    subtitle: const Text(
                      'The item location selected above will be visible on the campus map. Choose a public place where you can hand over this item.',
                    ),
                    value: _showOnRadar,
                    onChanged: _isSubmitting
                        ? null
                        : (v) => setState(() => _showOnRadar = v),
                  ),
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFCECE8),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFF9A3326)),
                ),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
                    ? SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: context.khidma.card,
                        ),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(_isSubmitting ? 'Saving…' : 'Post listing'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
