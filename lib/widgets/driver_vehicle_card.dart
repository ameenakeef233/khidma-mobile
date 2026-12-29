import 'package:flutter/material.dart';

import '../services/driver_vehicle_service.dart';
import 'khidma_design.dart';

class TripVehicleCard extends StatefulWidget {
  const TripVehicleCard({super.key, required this.kind, required this.tripId});

  final String kind;
  final String tripId;

  @override
  State<TripVehicleCard> createState() => _TripVehicleCardState();
}

class _TripVehicleCardState extends State<TripVehicleCard> {
  late final _service = DriverVehicleService();
  late final _vehicle = _service.tripVehicle(widget.kind, widget.tripId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DriverVehicle?>(
      future: _vehicle,
      builder: (context, snapshot) {
        final vehicle = snapshot.data;
        if (vehicle == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: KhidmaLayout.itemGap),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: KhidmaLayout.smallRadius,
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  DriverVehiclePhoto(
                    path: vehicle.photoPath,
                    service: _service,
                    width: 82,
                    height: 62,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Vehicle',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        Text(vehicle.model),
                        SelectableText(
                          vehicle.plateNumber,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class DriverVehiclePhoto extends StatefulWidget {
  const DriverVehiclePhoto({
    super.key,
    required this.path,
    required this.service,
    this.width = 60,
    this.height = 50,
    this.expandable = true,
  });

  final String? path;
  final DriverVehicleService service;
  final double width;
  final double height;
  final bool expandable;

  @override
  State<DriverVehiclePhoto> createState() => _DriverVehiclePhotoState();
}

class _DriverVehiclePhotoState extends State<DriverVehiclePhoto> {
  Future<String>? _url;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DriverVehiclePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  void _load() {
    final path = widget.path;
    _url = path == null ? null : widget.service.photoUrl(path);
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: context.khidma.actionSurface.withValues(alpha: .10),
      child: Icon(
        Icons.directions_car_outlined,
        color: context.khidma.mutedInk,
      ),
    );
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: FutureBuilder<String>(
          key: ValueKey(widget.path),
          future: _url,
          builder: (context, snapshot) {
            final url = snapshot.data;
            if (url == null) return placeholder;
            final photo = Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => placeholder,
            );
            if (!widget.expandable) return photo;
            return Semantics(
              button: true,
              label: 'View vehicle photo',
              child: GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => Dialog(
                    clipBehavior: Clip.antiAlias,
                    child: InteractiveViewer(
                      child: Image.network(
                        url,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            SizedBox(height: 160, child: placeholder),
                      ),
                    ),
                  ),
                ),
                child: photo,
              ),
            );
          },
        ),
      ),
    );
  }
}
