import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/marketplace_service.dart';
import '../widgets/app_overlay.dart';
import 'package:flutter/services.dart';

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
  late final TextEditingController _locationController;
  bool _isSubmitting = false;
  String? _error;

  String _dealMethod = 'meetup';
  late final TextEditingController _codFeeController;
  late final TextEditingController _meetupInfoController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.listing.name);
    _descriptionController = TextEditingController(
      text: widget.listing.description ?? '',
    );
    _priceController = TextEditingController(
      text: widget.listing.price.toStringAsFixed(2),
    );
    _locationController = TextEditingController(
      text: widget.listing.location ?? '',
    );
    _dealMethod = widget.listing.dealMethod;
    _codFeeController = TextEditingController(
      text: (widget.listing.codFee ?? 0).toStringAsFixed(2),
    );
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
      final codFee = double.tryParse(_codFeeController.text.trim());
      if (_dealMethod == 'cod' && (codFee == null || !codFee.isFinite || codFee < 0 || codFee > 5)) {
        setState(() => _error = 'COD fee must be between RM0 and RM5.');
        return;
      }
      if (_dealMethod == 'delivery' &&
          (widget.listing.pickupLat == null || widget.listing.pickupLng == null)) {
        setState(() => _error = 'A pickup location is required for delivery.');
        return;
      }
      await _marketplaceService.updateListing(
        listingId: widget.listing.id,
        name: name,
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        price: price,
        location: _locationController.text.trim().isEmpty
            ? null
            : _locationController.text.trim(),
        category: widget.listing.category,
        dealMethod: _dealMethod,
        pickupName: widget.listing.pickupName,
        pickupLat: widget.listing.pickupLat,
        pickupLng: widget.listing.pickupLng,
        codFee: _dealMethod == 'cod' ? codFee : null,
        meetupInfo: _dealMethod == 'meetup'
            ? _meetupInfoController.text.trim()
            : null,
      );
      if (mounted) {
        await AppOverlay.success('Listing updated', 'Your changes have been saved.');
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
      appBar: AppBar(title: const Text('Edit Listing')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
                labelText: 'Description',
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
            ),
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              value: 'cod',
              groupValue: _dealMethod,
              onChanged: (value) => setState(() => _dealMethod = value!),
              title: const Text('Cash on Delivery'),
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
            ),
            if (_dealMethod == 'meetup') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _meetupInfoController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Maklumat meetup',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 15),
            TextField(
              controller: _locationController,
              decoration: const InputDecoration(
                labelText: 'Lokasi',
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
                child: _isSubmitting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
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