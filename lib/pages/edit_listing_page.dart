import 'dart:io';
import '../widgets/listing_photos.dart';
import '../services/app_mode_service.dart';
import '../widgets/app_mode_host.dart';

import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/marketplace_service.dart';
import '../widgets/app_overlay.dart';
import '../widgets/marketplace_ui.dart';

import 'package:flutter/services.dart';

import '../models/selected_location.dart';
import '../widgets/location_autocomplete_field.dart';

class EditListingPage extends StatefulWidget {
  const EditListingPage({super.key, required this.listing});

  final MarketplaceListing listing;

  @override
  State<EditListingPage> createState() => _EditListingPageState();
}

class _EditListingPageState extends State<EditListingPage> {
  final _marketplaceService = MarketplaceService();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _priceController;
  late List<String> _imageUrls;
  List<File> _imageFiles = [];
  bool _isSubmitting = false;
  String? _error;
  SelectedLocation? _pickup;

  String _dealMethod = 'meetup';
  String? _condition;
  String _fulfillmentMethod = 'khidma';
  bool _showOnRadar = false;
  late final TextEditingController _meetupInfoController;

  @override
  void initState() {
    super.initState();
    _imageUrls = widget.listing.photos;
    _nameController = TextEditingController(text: widget.listing.name);
    _descriptionController = TextEditingController(
      text: widget.listing.description ?? '',
    );
    _priceController = TextEditingController(
      text: widget.listing.price.toStringAsFixed(2),
    );
    _dealMethod = widget.listing.dealMethod == 'cod'
        ? 'delivery'
        : widget.listing.dealMethod;
    _condition = widget.listing.condition;
    _fulfillmentMethod = widget.listing.sellerShips ? 'seller' : 'khidma';
    _showOnRadar = widget.listing.radarLocationPublic;
    if (widget.listing.pickupLat != null && widget.listing.pickupLng != null) {
      _pickup = SelectedLocation(
        placeId: '',
        name: widget.listing.pickupName ?? 'Pickup location',
        address: '',
        latitude: widget.listing.pickupLat!,
        longitude: widget.listing.pickupLng!,
      );
    }
    _meetupInfoController = TextEditingController(
      text: widget.listing.meetupInfo ?? '',
    );
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final name = _nameController.text.trim();
    final price = double.tryParse(_priceController.text.trim());

    if (name.isEmpty || price == null || !price.isFinite || price < 0) {
      setState(() => _error = 'Please enter a valid item name and price.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      if (_condition == null || _pickup == null) {
        setState(() => _error = 'Select the item condition and item location.');
        return;
      }
      await _marketplaceService.updateListing(
        listingId: widget.listing.id,
        imageUrls: _imageUrls,
        imageFiles: _imageFiles,
        condition: _condition!,
        radarLocationPublic: _showOnRadar,
        fulfillmentMethod: _dealMethod == 'delivery'
            ? _fulfillmentMethod
            : null,
        name: name,
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        price: price,
        location: _pickup!.name,
        category: widget.listing.category,
        dealMethod: _dealMethod,
        pickupName: _pickup?.name,
        pickupLat: _pickup?.latitude,
        pickupLng: _pickup?.longitude,
        meetupInfo: _dealMethod == 'meetup'
            ? _meetupInfoController.text.trim()
            : null,
      );
      if (mounted) {
        await AppOverlay.success(
          'Listing updated',
          'Your changes have been saved.',
        );
        if (mounted) Navigator.pop(context);
      }
    } on MarketplaceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Unable to save changes. Please try again.');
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
      appBar: AppBar(centerTitle: true, title: const Text('Edit Listing')),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 18),
            ListingPhotoPicker(
              urls: _imageUrls,
              files: _imageFiles,
              enabled: !_isSubmitting,
              onChanged: (urls, files) => setState(() {
                _imageUrls = urls;
                _imageFiles = files;
              }),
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
                  selectedLocation: _pickup,
                  enabled: !_isSubmitting,
                  onSelected: (v) => setState(() => _pickup = v),
                  onChanged: () => setState(() => _pickup = null),
                ),
              ],
            ),

            const SizedBox(height: 18),
            MarketSection(
              title: 'Campus visibility',
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Show item location on Live Radar'),
                  subtitle: const Text(
                    'The selected item location will be visible on the campus map. Choose a public handover place.',
                  ),
                  value: _showOnRadar,
                  onChanged: _isSubmitting
                      ? null
                      : (v) => setState(() => _showOnRadar = v),
                ),
              ],
            ),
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
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(_isSubmitting ? 'Saving…' : 'Save Changes'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
