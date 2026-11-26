import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import '../services/marketplace_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/app_overlay.dart';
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
  final _locationController = TextEditingController();
  final _picker = ImagePicker();
  File? _imageFile;
  bool _isSubmitting = false;
  String? _error;
  String? _category;
  String _dealMethod = 'meetup';
  final _codFeeController = TextEditingController(text: '0');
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

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
    );
    if (picked != null) {
      setState(() => _imageFile = File(picked.path));
    }
  }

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
      final codFee = double.tryParse(_codFeeController.text.trim());
      if (_dealMethod == 'cod' && (codFee == null || !codFee.isFinite || codFee < 0 || codFee > 5)) {
        setState(() => _error = 'COD fee must be between RM0 and RM5.');
        return;
      }
      if (_dealMethod == 'delivery' && _pickupLocation == null) {
        setState(() => _error = 'Please select an item pickup location.');
        return;
      }
      await _marketplaceService.createListing(
        name: name,
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        price: price,
        location: _locationController.text.trim().isEmpty
            ? null
            : _locationController.text.trim(),
        category: _category,
        dealMethod: _dealMethod,
        codFee: _dealMethod == 'cod' ? codFee : null,
        meetupInfo: _dealMethod == 'meetup'
            ? _meetupInfoController.text.trim()
            : null,
        pickupName: _dealMethod == 'delivery' ? _pickupLocation!.name : null,
        pickupLat: _dealMethod == 'delivery' ? _pickupLocation!.latitude : null,
        pickupLng: _dealMethod == 'delivery' ? _pickupLocation!.longitude : null,
        imageFile: _imageFile,
      );
      if (mounted) {
        await AppOverlay.success('Listing published', 'Your item is now available in Marketplace.');
        if (mounted) Navigator.pop(context);
      }
    } on MarketplaceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _locationController.dispose();
    _codFeeController.dispose();
    _meetupInfoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Listing')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: _pickImage,
              child: Container(
                height: 180,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: KhidmaColors.card,
                  borderRadius: KhidmaLayout.cardRadius,
                  border: Border.all(color: const Color(0xFFE6EAE7)),
                ),
                child: _imageFile == null
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_a_photo_outlined,
                            color: KhidmaColors.primary,
                            size: 32,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Add photos',
                            style: TextStyle(color: KhidmaColors.mutedInk),
                          ),
                        ],
                      )
                    : ClipRRect(
                        borderRadius: KhidmaLayout.cardRadius,
                        child: Image.file(_imageFile!, fit: BoxFit.cover),
                      ),
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Item name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 15),
            TextField(
              controller: _descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Penerangan (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 15),
            TextField(
              controller: _priceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              decoration: const InputDecoration(
                labelText: 'Price (RM)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Deal method',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              value: 'delivery',
              groupValue: _dealMethod,
              onChanged: (value) => setState(() => _dealMethod = value!),
              title: const Text('Delivery (Khidma)'),
              subtitle: const Text('Buyers can pay online when you enable the Buy button.'),
            ),
            if (_dealMethod == 'delivery') ...[
              const SizedBox(height: 8),
              LocationAutocompleteField(
                label: 'Item pickup location',
                icon: Icons.storefront_outlined,
                selectedLocation: _pickupLocation,
                onSelected: (location) =>
                    setState(() => _pickupLocation = location),
                currentLatitude: _currentLat,
                currentLongitude: _currentLng,
              ),
            ],
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              value: 'cod',
              groupValue: _dealMethod,
              onChanged: (value) => setState(() => _dealMethod = value!),
              title: const Text('Cash on Delivery'),
              subtitle: const Text('Cash on delivery; you can set a fee.'),
            ),
            if (_dealMethod == 'cod') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _codFeeController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Fee COD (RM 0 - RM 5)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              value: 'meetup',
              groupValue: _dealMethod,
              onChanged: (value) => setState(() => _dealMethod = value!),
              title: const Text('Meetup'),
              subtitle: const Text('Meet the buyer in person.'),
            ),
            if (_dealMethod == 'meetup') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _meetupInfoController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Meetup details (e.g. near the UiTM prayer hall)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 15),
            Text(
              'Kategori',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children:
                  [
                    {'value': 'electronics', 'label': 'Electronics'},
                    {'value': 'books', 'label': 'Books & Notes'},
                    {'value': 'fashion', 'label': 'Fashion'},
                    {'value': 'furniture', 'label': 'Furniture & Home'},
                    {'value': 'sports', 'label': 'Sports & Outdoor'},
                    {'value': 'others', 'label': 'Others'},
                  ].map((cat) {
                    return ChoiceChip(
                      label: Text(cat['label']!),
                      selected: _category == cat['value'],
                      onSelected: (_) =>
                          setState(() => _category = cat['value']),
                    );
                  }).toList(),
            ),
            const SizedBox(height: 15),
            TextField(
              controller: _locationController,
              decoration: const InputDecoration(
                labelText: 'Location (optional)',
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
                onPressed: _isSubmitting ? null : _submit,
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
                    : const Text('Post listing'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}