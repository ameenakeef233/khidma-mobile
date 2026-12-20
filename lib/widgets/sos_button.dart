import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/sos_service.dart';
import 'app_overlay.dart';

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
            child: const Text('Cancel'),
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

    try {
      final opened = await AppOverlay.run<bool>(
        'Preparing emergency call...',
        () async {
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

          return launchUrl(
            Uri.parse('tel:999'),
            mode: LaunchMode.externalApplication,
          );
        },
      );

      if (opened) {
        await AppOverlay.info(
          'Emergency dialer opened',
          'Call 999 if you need immediate assistance.',
        );
      } else {
        await AppOverlay.error(
          'Unable to open dialer',
          'Please call 999 manually.',
        );
      }
    } catch (error) {
      await AppOverlay.error(
        'SOS action failed',
        'Please call 999 manually. $error',
      );
    }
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