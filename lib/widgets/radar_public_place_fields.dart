import 'package:flutter/material.dart';

import '../services/radar_publication_service.dart';
import 'khidma_design.dart';

class RadarPublicPlaceFields extends StatefulWidget {
  const RadarPublicPlaceFields({
    super.key,
    required this.carpool,
    required this.onChanged,
    this.pickupId,
    this.service,
    this.onPlaceSelected,
  });
  final bool carpool;
  final String? pickupId;
  final RadarPublicationService? service;
  final ValueChanged<RadarPublicPlace>? onPlaceSelected;
  final ValueChanged<String?> onChanged;
  @override
  State<RadarPublicPlaceFields> createState() => _RadarPublicPlaceFieldsState();
}

class _RadarPublicPlaceFieldsState extends State<RadarPublicPlaceFields> {
  late Future<List<RadarPublicPlace>> places =
      (widget.service ?? RadarPublicationService()).places();
  @override
  Widget build(BuildContext context) => FutureBuilder<List<RadarPublicPlace>>(
    future: places,
    builder: (context, snapshot) {
      if (snapshot.hasError || snapshot.hasData && snapshot.data!.isEmpty) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Live Radar setup is unavailable on this server. Retry, or turn off map visibility to continue.',
              style: TextStyle(color: context.khidma.mutedInk),
            ),
            TextButton(
              onPressed: () => setState(
                () => places = (widget.service ?? RadarPublicationService())
                    .places(),
              ),
              child: const Text('Retry public places'),
            ),
          ],
        );
      }
      if (!snapshot.hasData) return const LinearProgressIndicator();
      final rows = snapshot.data!;
      Widget field(String label, String? id, ValueChanged<String?> changed) =>
          DropdownButtonFormField<String>(
            key: ValueKey('$label:$id'),
            initialValue: rows.any((p) => p.placeId == id) ? id : null,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final p in rows)
                DropdownMenuItem(
                  value: p.placeId,
                  child: Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) {
              changed(id);
              if (id != null) {
                widget.onPlaceSelected?.call(
                  rows.firstWhere((p) => p.placeId == id),
                );
              }
            },
          );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.carpool
                ? 'Choose a verified public pickup where passengers can meet you. Live Radar shows the ride destination.'
                : 'Choose a verified public place to meet your buyer.',
            style: TextStyle(color: context.khidma.mutedInk),
          ),
          const SizedBox(height: 12),
          field(
            widget.carpool ? 'Public pickup point' : 'Public meetup for Radar',
            widget.pickupId,
            widget.onChanged,
          ),
        ],
      );
    },
  );
}

Future<void> manageRadarPublicPlaces(
  BuildContext context,
  String kind,
  String id,
) async {
  final service = RadarPublicationService();
  try {
    final row = await service.points(kind, id);
    if (!context.mounted) return;
    final carpool = kind == 'carpool';
    final name = row[carpool ? 'destination_name' : 'pickup_name'] as String?;
    var visible =
        row[carpool ? 'radar_destination_public' : 'radar_location_public'] ==
        true;
    var saving = false;
    String? error;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                carpool
                    ? 'Carpool destination on Radar'
                    : 'Item location on Radar',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(
                name ?? 'Edit this listing to select its item location first.',
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show on Live Radar'),
                subtitle: Text(
                  carpool
                      ? 'This destination will be visible to other students.'
                      : 'This item location will be visible to other students.',
                ),
                value: visible,
                onChanged: saving ? null : (v) => setState(() => visible = v),
              ),
              if (error != null)
                Text(error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: saving || (visible && name == null)
                    ? null
                    : () async {
                        setState(() => saving = true);
                        try {
                          await service.setVisibility(kind, id, visible);
                          if (context.mounted) Navigator.pop(context);
                        } catch (_) {
                          if (context.mounted)
                            setState(() {
                              saving = false;
                              error =
                                  'Unable to update Radar visibility. Try again.';
                            });
                        }
                      },
                child: Text(saving ? 'Saving…' : 'Save visibility'),
              ),
            ],
          ),
        ),
      ),
    );
  } catch (_) {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to load Radar settings. Please try again.'),
        ),
      );
  }
}
