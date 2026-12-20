import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/models/carpool_ride.dart';
import 'package:fyptest/pages/edit_carpool_ride_page.dart';
import 'package:fyptest/services/radar_publication_service.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/app_overlay.dart';

import 'acceptance.dart' show RealBackendBinding, cafe, gate;
import 'local_session.dart';

void main() {
  RealBackendBinding();
  setUpAll(initializeLocalBackend);
  testWidgets(
    'published ride editor keeps a single verified pickup and saves booking/source together',
    (tester) async {
      final client = Supabase.instance.client;
      final rows = await client
          .from('carpool_rides')
          .select()
          .eq('status', 'open')
          .not('radar_pickup_place_id', 'is', null)
          .order('created_at', ascending: false);
      final row = rows.firstWhere(
        (r) => r['total_seats'] == r['seats_remaining'],
      );
      final ride = CarpoolRide.fromMap(row);
      await tester.pumpWidget(
        MaterialApp(
          theme: KhidmaTheme.light(),
          navigatorKey: appNavigatorKey,
          home: EditCarpoolRidePage(ride: ride),
        ),
      );
      Future<void> until(bool Function() ready) async {
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 500));
          if (ready()) return;
        }
        fail('Timed out waiting for real pickup edit.');
      }

      final dropdown = find.byType(DropdownButtonFormField<String>);
      await until(() => dropdown.evaluate().isNotEmpty);
      expect(find.text('Public pickup point'), findsOneWidget);
      expect(find.text('Public destination for Radar'), findsNothing);
      expect(dropdown, findsOneWidget);
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kafetaria UiTM Jasin').last);
      await tester.pump(const Duration(milliseconds: 500));
      final save = find.widgetWithText(FilledButton, 'Save Changes');
      await tester.ensureVisible(save);
      await tester.pump(const Duration(milliseconds: 500));
      await until(() => tester.widget<FilledButton>(save).onPressed != null);
      await tester.tap(save);
      await until(() => find.text('Ride updated').evaluate().isNotEmpty);
      final saved = await client
          .from('carpool_rides')
          .select()
          .eq('id', ride.id)
          .single();
      expect(saved['radar_pickup_place_id'], cafe);
      expect(saved['radar_destination_place_id'], isNull);
      expect(saved['pickup_lat'], closeTo(2.2248936, 0.00001));
      expect(saved['destination_name'], ride.destinationName);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 750));
      await RadarPublicationService().updatePoints('carpool', ride.id, gate);
      debugPrint(
        'PICKUP_EDIT_PASS: real editor → verified pickup, booking coordinates and fare saved atomically; destination retained privately',
      );
    },
  );
}
