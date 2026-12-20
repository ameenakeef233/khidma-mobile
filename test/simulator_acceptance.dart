// Run on an iOS simulator with flutter run -t test/simulator_acceptance.dart
// and KHIDMA_JASIN_FIXTURE as a compact JSON --dart-define. No hosted writes.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyptest/pages/campus_radar_page.dart';
import 'package:fyptest/pages/delivery_request_page.dart';
import 'package:fyptest/services/campus_service.dart';
import 'package:fyptest/services/routes_service.dart';
import 'package:fyptest/widgets/campus_radar_results.dart';
import 'package:fyptest/widgets/app_overlay.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

import 'support/jasin_simulator_app.dart' show JasinSimulatorBackend;

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  final data = Map<String, dynamic>.from(
    jsonDecode(const String.fromEnvironment('KHIDMA_JASIN_FIXTURE')),
  );
  setUpAll(() async {
    await Supabase.initialize(
      url: 'https://local-qa.invalid',
      publishableKey: 'synthetic-key',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
      httpClient: MockClient((r) async => http.Response('[]', 200)),
    );
  });
  testWidgets('native simulator Radar gestures, filters and source changes', (
    tester,
  ) async {
    final backend = JasinSimulatorBackend(data);
    await backend.signIn();
    await tester.pumpWidget(
      MaterialApp(
        theme: KhidmaTheme.light(),
        home: CampusRadarPage(
          service: CampusService(
            client: backend.client,
            invalidations: backend.changes.stream,
          ),
        ),
      ),
    );
    for (var attempt = 0; attempt < 24; attempt++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (tester.widget<GoogleMap>(find.byType(GoogleMap)).markers.length == 3) break;
      if (attempt % 4 == 3) {
        await tester.tap(find.byTooltip('Refresh area'));
      }
    }
    expect(tester.widget<GoogleMap>(find.byType(GoogleMap)).markers.length, 3);
    final sheet = tester
        .widget<DraggableScrollableSheet>(find.byType(DraggableScrollableSheet))
        .controller!;
    final initial = sheet.size;
    final start =
        tester.getTopLeft(find.byType(CampusRadarResults)) +
        const Offset(120, 30);
    await tester.dragFrom(start, const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(sheet.size, greaterThan(initial));
    final expanded = sheet.size;
    await tester.dragFrom(
      tester.getTopLeft(find.byType(CampusRadarResults)) +
          const Offset(120, 30),
      const Offset(0, 200),
    );
    await tester.pumpAndSettle();
    expect(sheet.size, lessThan(expanded));
    backend.scenario('Seats: 1');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.textContaining('1 seat left'), findsOneWidget);
    backend.scenario('Full and sold');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(tester.widget<GoogleMap>(find.byType(GoogleMap)).markers.length, 1);
    backend.scenario('Complete food request');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('13 completed food requests'), findsOneWidget);
    await tester.ensureVisible(
      find.widgetWithText(ChoiceChip, 'Popular Food Spots'),
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Popular Food Spots'));
    await tester.pumpAndSettle();
    expect(tester.widget<GoogleMap>(find.byType(GoogleMap)).markers.length, 1);
    backend.scenario('Radar offline');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('Unable to load this area. Try again.'), findsOneWidget);
    backend.scenario('Radar online');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('13 completed food requests'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await backend.changes.close();
    await backend.client.dispose();
  });
  testWidgets(
    'native simulator food booking keeps items, scope and instructions',
    (tester) async {
      final backend = JasinSimulatorBackend(data);
      await backend.signIn();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: appNavigatorKey,
          theme: KhidmaTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: DeliveryRequestPage(
                deliveryService: backend.deliveryService(),
                placesService: backend.placesService(),
                routesService: RoutesService(client: backend.client),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder field(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );
      await tester.enterText(field('Food items'), 'Chicken rice\nIced tea');
      await tester.enterText(
        field('Additional instructions (optional)'),
        '2 rice, 1 tea. Less spicy.',
      );
      await tester.enterText(field('Maximum item budget'), '25');
      await tester.ensureVisible(field('Pickup location'));
      await tester.enterText(field('Pickup location'), 'Kafetaria');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Kafetaria UiTM Jasin'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(field('Drop-off location'));
      await tester.enterText(
        field('Drop-off location'),
        'main gate',
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'UiTM Jasin main gate'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('SEND REQUEST'));
      await tester.tap(find.text('SEND REQUEST'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Finding runner...'), findsOneWidget);
      expect(backend.booking!['pickup_scope'], 'inside');
      expect(backend.booking!['food_items'], ['Chicken rice', 'Iced tea']);
      expect(backend.booking!['instructions'], '2 rice, 1 tea. Less spicy.');
      backend.scenario('Accept delivery');
      await tester.pump();
      expect(find.text('Runner found!'), findsOneWidget);
      backend.scenario('Complete delivery');
      await tester.pump();
      expect(find.text('Delivery completed'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await backend.changes.close();
      await backend.client.dispose();
    },
  );
}
