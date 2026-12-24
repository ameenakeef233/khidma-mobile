import 'radar_photo.dart';
import 'package:flutter/material.dart';

import 'khidma_design.dart';

const radarCategories = {
  'carpool': (
    label: 'Available Carpool',
    icon: Icons.directions_car_outlined,
    color: Color(0xFF287654),
  ),
  'listing': (
    label: 'Marketplace Listings',
    icon: Icons.storefront_outlined,
    color: Color(0xFF376AB0),
  ),
  'delivery': (
    label: 'Delivery Pickup Hotspots',
    icon: Icons.delivery_dining_outlined,
    color: Color(0xFFB46C24),
  ),
  'solo': (
    label: 'Private Ride Destinations',
    icon: Icons.local_taxi_outlined,
    color: Color(0xFF8B56A3),
  ),
};

class CampusRadarResults extends StatelessWidget {
  const CampusRadarResults({
    super.key,
    required this.rows,
    required this.controller,
    required this.onSelect,
    required this.onRefresh,
    this.selected,
    this.error,
    this.loading = false,
    this.category,
  });
  final List<Map<String, dynamic>> rows;
  final ScrollController controller;
  final ValueChanged<Map<String, dynamic>> onSelect;
  final VoidCallback onRefresh;
  final String? selected, error;
  final bool loading;
  final String? category;

  @override
  Widget build(BuildContext context) => ListView(
    controller: controller,
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
    children: [
      Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 12),
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: Colors.grey.shade300,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
      Row(
        children: [
          Expanded(
            child: Text(
              'In this area',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: 'Refresh area',
            onPressed: loading ? null : onRefresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      Text(
        'Item locations · Carpool destinations · Student hotspots',
        style: TextStyle(color: context.khidma.mutedInk, fontSize: 12),
      ),
      const SizedBox(height: 16),
      if (loading) const LinearProgressIndicator(),
      if (error != null) ...[
        Text(error!),
        TextButton(onPressed: onRefresh, child: const Text('Retry')),
      ] else if (rows.isEmpty && !loading)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            category == 'delivery' || category == 'solo'
                ? 'Hotspots appear at public places used by at least three students in completed trips or requests over the last 30 days.'
                : 'No public results here. Move the map or choose another category.',
          ),
        ),
      for (final row in rows) _card(context, row),
    ],
  );

  Widget _card(BuildContext context, Map<String, dynamic> row) {
    final category = radarCategories[row['kind']];
    if (category == null) return const SizedBox.shrink();
    final d = Map<String, dynamic>.from(row['details'] as Map? ?? {});
    if (['delivery', 'solo'].contains(row['kind']) &&
        (row['resource_id'] != null || d['completed_requests'] is! num))
      return const SizedBox.shrink();
    final lines = <String>[];
    String money(dynamic value) => 'RM ${(value as num).toStringAsFixed(2)}';
    if (row['kind'] == 'carpool') {
      lines.add('Driver · ${d['driver_name'] ?? 'Campus driver'}');
      lines.add('Destination · ${d['destination']}');
      final date = DateTime.tryParse(
        d['departure_at']?.toString() ?? '',
      )?.toLocal();
      if (date != null) {
        lines.add(
          'Departs ${MaterialLocalizations.of(context).formatShortDate(date)} · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(date))}',
        );
      }
      if (d['fare'] is num) {
        lines.add(
          '${money(d['fare'])} / seat · ${d['seats_remaining']} ${d['seats_remaining'] == 1 ? 'seat' : 'seats'} left',
        );
      }
    } else if (row['kind'] == 'listing') {
      if (d['price'] is num) lines.add(money(d['price']));
      if ((d['description'] as String? ?? '').isNotEmpty) {
        lines.add(d['description']);
      }
      lines.add('Item location · ${d['item_location']}');
    } else {
      lines.add(
        '${d['completed_requests']} completed ${row['kind'] == 'delivery' ? 'delivery requests' : 'private rides'} · Last 30 days',
      );
      lines.add(
        row['kind'] == 'delivery'
            ? 'Popular pickup location'
            : 'Popular destination',
      );
      lines.add('Aggregated from completed requests only');
    }
    return Padding(
      key: ValueKey('radar-result:${row['id']}'),
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: row['id'] == selected
            ? context.khidma.softGreen
            : context.khidma.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: row['id'] == selected
                ? category.color
                : const Color(0xFFE6EAE7),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onSelect(row),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (['listing', 'carpool'].contains(row['kind']))
                  RadarPhoto(row: row)
                else
                  CircleAvatar(
                    backgroundColor: category.color.withValues(alpha: .1),
                    child: Icon(category.icon, color: category.color),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.label,
                        style: TextStyle(
                          color: category.color,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        row['title'] as String,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      for (final line in lines)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(line),
                        ),
                    ],
                  ),
                ),
                if (row['kind'] != 'food')
                  const Icon(Icons.chevron_right, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
