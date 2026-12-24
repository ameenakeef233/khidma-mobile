import 'package:flutter/material.dart';

import '../models/selected_location.dart';
import '../services/campus_service.dart';
import 'campus_ui.dart';
import 'khidma_design.dart';

class TransportPopularPlaces extends StatelessWidget {
  const TransportPopularPlaces({
    super.key,
    this.service,
    this.collapsible = false,
    required this.onSelect,
  });
  final CampusService? service;
  final bool collapsible;
  final ValueChanged<SelectedLocation> onSelect;
  @override
  Widget build(BuildContext context) {
    if (!CampusService.enabled && service == null) {
      return const SizedBox.shrink();
    }
    final campus = service ?? CampusService();
    return CampusFeed<List<Map<String, dynamic>>>(
      service: campus,
      load: () => campus.radar(-90, -180, 90, 180),
      builder: (context, rows) {
        final places =
            rows
                .where(
                  (row) =>
                      row['kind'] == 'solo' &&
                      row['lat'] is num &&
                      row['lng'] is num &&
                      row['details'] is Map &&
                      (row['details'] as Map)['completed_requests'] is num &&
                      ((row['details'] as Map)['completed_requests'] as num? ??
                              0) >
                          0 &&
                      (row['lat'] as num).isFinite &&
                      (row['lng'] as num).isFinite &&
                      (row['lat'] as num).abs() <= 90 &&
                      (row['lng'] as num).abs() <= 180 &&
                      ((row['lat'] as num) != 0 || (row['lng'] as num) != 0),
                )
                .toList()
              ..sort(
                (a, b) => ((b['details'] as Map)['completed_requests'] as num)
                    .compareTo(
                      (a['details'] as Map)['completed_requests'] as num,
                    ),
              );
        if (places.isEmpty) return const SizedBox.shrink();
        final destinations = Material(
          color: context.khidma.card,
          borderRadius: KhidmaLayout.cardRadius,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (index, row) in places.take(3).indexed) ...[
                if (index > 0)
                  const Divider(indent: 64, endIndent: 16, height: 1),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: Icon(
                    Icons.place_outlined,
                    color: context.khidma.accent,
                  ),
                  title: Text(
                    row['title'] as String? ?? 'Campus destination',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${(row['details'] as Map)['completed_requests']} completed rides',
                  ),
                  trailing: IconButton(
                    tooltip: 'Save destination',
                    icon: const Icon(Icons.bookmark_border_rounded),
                    onPressed: () => campusRun(
                      'Saving destination…',
                      () => campus.action('save_place', {
                        'name': row['title'] as String? ?? 'Campus destination',
                        'lat': row['lat'],
                        'lng': row['lng'],
                      }),
                    ),
                  ),
                  onTap: () {
                    final name =
                        row['title'] as String? ?? 'Campus destination';
                    onSelect(
                      SelectedLocation(
                        placeId: '',
                        name: name,
                        address: name,
                        latitude: (row['lat'] as num).toDouble(),
                        longitude: (row['lng'] as num).toDouble(),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        );
        if (collapsible) {
          return Padding(
            padding: const EdgeInsets.only(top: KhidmaLayout.sectionGap),
            child: Material(
              color: context.khidma.card,
              shape: RoundedRectangleBorder(
                borderRadius: KhidmaLayout.cardRadius,
                side: BorderSide(color: context.khidma.softGreen),
              ),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                tilePadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                leading: Icon(
                  Icons.trending_up_rounded,
                  color: context.khidma.accent,
                ),
                title: const Text(
                  'Popular destinations',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'From completed campus rides',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.khidma.mutedInk,
                  ),
                ),
                children: [destinations],
              ),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Popular destinations',
                style: KhidmaLayout.sectionTitle,
              ),
              const SizedBox(height: 6),
              Text(
                'From completed campus rides in the last 30 days.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: context.khidma.mutedInk,
                ),
              ),
              const SizedBox(height: 12),
              destinations,
            ],
          ),
        );
      },
    );
  }
}
