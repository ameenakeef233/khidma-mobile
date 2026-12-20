import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/models/campus_pickup_area.dart';
import 'package:fyptest/models/selected_location.dart';

void main() {
  final data = jsonDecode(
    File('deployment/uitm-jasin/verified_locations.json').readAsStringSync(),
  );
  final area = CampusPickupArea.fromMap(
    Map<String, dynamic>.from(data['area']),
  );
  SelectedLocation point(double lat, double lng) => SelectedLocation(
    placeId: 'qa',
    name: 'QA',
    address: '',
    latitude: lat,
    longitude: lng,
  );
  test('verified public venues fall in their correct campus scope', () {
    for (final item in data['restaurants']) {
      final p = point(
        (item['latitude'] as num).toDouble(),
        (item['longitude'] as num).toDouble(),
      );
      expect(
        area.accepts(
          p,
          item['name'] == 'Kafetaria UiTM Jasin' ? 'inside' : 'outside',
        ),
        true,
      );
    }
  });
  test(
    'polygon excludes off-campus bbox corners and includes boundary vertices',
    () {
      expect(area.contains(point(2.222, 102.458)), false);
      for (final vertex in area.boundary) {
        expect(area.contains(point(vertex[1], vertex[0])), true);
      }
      expect(area.contains(point(2.2213407, 102.4531015)), true);
    },
  );
}
