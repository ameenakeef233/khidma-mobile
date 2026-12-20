import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:fyptest/navigation/main_navigation.dart';
import 'package:fyptest/pages/campus_radar_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/navigation_attention_service.dart';

import 'support/fake_google_maps.dart';

class OffscreenRadar implements CampusService {
  final calls = <List<double>>[];
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  Future<List<Map<String, dynamic>>> radar(
    double s,
    double w,
    double n,
    double e,
  ) async {
    calls.add([s, w, n, e]);
    if (s != -90 || n != 90) return [];
    return [
      {
        'id': 'item1',
        'kind': 'listing',
        'resource_id': 'item1',
        'title': 'Campus book',
        'lat': 2.487,
        'lng': 102.729,
      },
      {
        'id': 'item2',
        'kind': 'listing',
        'resource_id': 'item2',
        'title': 'Campus lamp',
        'lat': 2.513,
        'lng': 102.821,
      },
    ];
  }

  @override
  Stream<T> watch<T>(Future<T> Function() query) => Stream.fromFuture(query());
}

void main() {
  for (final driver in [false, true]) {
    testWidgets(
      'bottom tabs reflect pending activity and clear after resolution: driver=$driver',
      (tester) async {
        final source = StreamController<NavigationAttention>.broadcast();
        addTearDown(source.close);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              bottomNavigationBar: MainNavigationBar(
                isDriver: driver,
                selectedIndex: 0,
                onSelected: (_) {},
                attentionStream: source.stream,
              ),
            ),
          ),
        );
        source.add(
          const NavigationAttention({
            'home': 1,
            'transport': 2,
            'marketplace': 3,
            'community': 4,
            'profile': 5,
            'dashboard': 1,
            'jobs': 2,
            'earnings': 3,
          }),
        );
        await tester.pumpAndSettle();
        final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        for (final destination
            in bar.destinations.cast<NavigationDestination>()) {
          expect((destination.icon as Badge).isLabelVisible, true);
          expect((destination.selectedIcon as Badge).isLabelVisible, true);
        }
        source.add(const NavigationAttention());
        await tester.pumpAndSettle();
        for (final destination
            in tester
                .widget<NavigationBar>(find.byType(NavigationBar))
                .destinations
                .cast<NavigationDestination>()) {
          expect((destination.icon as Badge).isLabelVisible, false);
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'Radar initially fits actual item pins outside the old campus view and can show them again',
    (tester) async {
      useFakeGoogleMaps();
      final service = OffscreenRadar();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 300,
              child: CampusRadarPage(embedded: true, service: service),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(service.calls.first, [-90, -180, 90, 180]);
      expect(
        tester.widget<GoogleMap>(find.byType(GoogleMap)).markers,
        hasLength(2),
      );
      final update = lastFakeGoogleMaps!.cameraUpdates.last.toJson();
      expect(jsonEncode(update), contains('102.729'));
      expect(jsonEncode(update), contains('102.821'));
      final map = tester.widget<GoogleMap>(find.byType(GoogleMap));
      map.onCameraMove!(
        const CameraPosition(target: LatLng(2.22, 102.45), zoom: 14),
      );
      map.onCameraIdle!();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(tester.widget<GoogleMap>(find.byType(GoogleMap)).markers, isEmpty);
      await tester.tap(find.byTooltip('Show all pins'));
      await tester.pumpAndSettle();
      expect(find.text('Campus Live Radar'), findsNothing);
      expect(
        tester.widget<GoogleMap>(find.byType(GoogleMap)).markers,
        hasLength(2),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
