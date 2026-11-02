import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/sos_service.dart';

class SosButton extends StatelessWidget {
  const SosButton({
    super.key,
    required this.referenceType,
    required this.referenceId,
  });

  final String referenceType;
  final String referenceId;

  Future<void> _trigger(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('SOS — Emergency'),
        content: const Text(
          'Ini akan buka dail telefon ke talian kecemasan (999). Teruskan?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('SOS Sekarang'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    double? lat;
    double? lng;
    try {
      final position = await Geolocator.getCurrentPosition();
      lat = position.latitude;
      lng = position.longitude;
    } catch (_) {}

    await SosService().triggerSos(
      referenceType: referenceType,
      referenceId: referenceId,
      lat: lat,
      lng: lng,
    );

    await launchUrl(Uri.parse('tel:999'), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        icon: const Icon(Icons.sos, color: Colors.red),
        label: const Text('SOS', style: TextStyle(color: Colors.red)),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Colors.red),
        ),
        onPressed: () => _trigger(context),
      ),
    );
  }
}