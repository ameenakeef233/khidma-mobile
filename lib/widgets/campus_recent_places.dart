import 'package:flutter/material.dart';

import '../models/selected_location.dart';
import '../services/campus_service.dart';
import '../pages/transportpage.dart';
import 'campus_ui.dart';
import 'khidma_design.dart';

class CampusRecentPlaces extends StatelessWidget {
  const CampusRecentPlaces({
    super.key,
    this.compact = false,
    this.transportStyle = false,
    this.service,
    this.onSelected,
  });
  final CampusService? service;
  final ValueChanged<SelectedLocation>? onSelected;
  final bool compact;
  final bool transportStyle;
  @override
  Widget build(BuildContext context) {
    final service = this.service ?? CampusService();
    return CampusFeed(
      service: service,
      load: () async {
        final rows = await Future.wait([
          service.client
              .from('transport_bookings')
              .select('destination_name,destination_lat,destination_lng')
              .eq('rider_id', service.userId)
              .order('created_at', ascending: false)
              .limit(15),
          service.client
              .from('campus_saved_places')
              .select()
              .eq('user_id', service.userId)
              .limit(30),
        ]);
        final places = <String, Map<String, dynamic>>{};
        for (final row in rows[1]) {
          places['${row['lat']},${row['lng']}'] = row;
        }
        for (final row in rows[0]) {
          if (row['destination_lat'] == null ||
              row['destination_lng'] == null) {
            continue;
          }
          final lat = row['destination_lat'], lng = row['destination_lng'];
          places.putIfAbsent(
            '$lat,$lng',
            () => {'name': row['destination_name'], 'lat': lat, 'lng': lng},
          );
        }
        return places.values.take(8).toList();
      },
      builder: (context, places) => places.isEmpty
          ? const SizedBox.shrink()
          : compact
          ? _compact(context, places, service)
          : Padding(
              padding: const EdgeInsets.only(top: 12),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                leading: const Icon(Icons.history_rounded),
                tilePadding: EdgeInsets.zero,
                title: Text('Recent & saved places', style: campusTitle),
                children: [
                  for (final place in places)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(place['name'], style: campusTitle),
                      leading: const Icon(Icons.place_outlined),
                      trailing: IconButton(
                        tooltip: place['id'] == null
                            ? 'Save destination'
                            : 'Remove saved destination',
                        icon: Icon(
                          place['id'] == null
                              ? Icons.bookmark_border
                              : Icons.bookmark,
                        ),
                        onPressed: () => campusRun(
                          'Updating saved destination…',
                          () => service.action(
                            place['id'] == null ? 'save_place' : 'delete_place',
                            place,
                          ),
                        ),
                      ),
                      onTap: () => _open(context, place),
                    ),
                ],
              ),
            ),
    );
  }

  void _open(BuildContext context, Map<String, dynamic> place) {
    final destination = SelectedLocation(
      placeId: 'recent',
      name: place['name'],
      address: place['name'],
      latitude: (place['lat'] as num).toDouble(),
      longitude: (place['lng'] as num).toDouble(),
    );
    if (onSelected != null) {
      onSelected!(destination);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            TransportPage(initialDestination: destination, reviewOnReady: true),
      ),
    );
  }

  Widget _compact(
    BuildContext context,
    List<Map<String, dynamic>> places,
    CampusService service,
  ) {
    final scaler = MediaQuery.textScalerOf(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Saved & recent places', style: KhidmaLayout.sectionTitle),
          const SizedBox(height: 10),
          SizedBox(
            height: 42 + scaler.scale(14) * 2.8 + scaler.scale(11) * 1.4,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: places.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final place = places[index];
                return SizedBox(
                  width: transportStyle ? 196 : 230,
                  child: Material(
                    color: context.khidma.card,
                    borderRadius: transportStyle
                        ? KhidmaLayout.cardRadius
                        : BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _open(context, place),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    place['name'],
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      height: 1.3,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: place['id'] == null
                                      ? 'Save destination'
                                      : 'Remove saved destination',
                                  icon: Icon(
                                    place['id'] == null
                                        ? Icons.bookmark_border
                                        : Icons.bookmark,
                                    size: 21,
                                    color: context.khidma.accent,
                                  ),
                                  onPressed: () => campusRun(
                                    'Updating saved destination…',
                                    () => service.action(
                                      place['id'] == null
                                          ? 'save_place'
                                          : 'delete_place',
                                      place,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              place['id'] == null
                                  ? 'Current pickup · Leave now'
                                  : 'Saved · Current pickup · Leave now',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.3,
                                color: context.khidma.mutedInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
