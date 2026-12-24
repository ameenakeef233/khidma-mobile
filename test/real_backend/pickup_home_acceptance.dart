// Real create-to-map checks plus Home/Explore separation on the native simulator.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/main.dart' show KhidmaApp;
import 'package:fyptest/pages/homepage.dart';
import 'package:fyptest/pages/explore_page.dart';
import 'package:fyptest/pages/my_activity_page.dart';

import 'acceptance.dart' as radar;

void main() {
  radar.main();
  testWidgets(
    'native Home resumes activity while Explore owns the service grid',
    (tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const KhidmaApp());
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.text('Your campus, today.'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('My Activity'), 180);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(HomeActionPanel), findsOneWidget);
      final panel = find.byType(HomeActionPanel);
      for (final label in ['Ride', 'Carpool', 'Delivery', 'Marketplace']) {
        expect(
          find.descendant(of: panel, matching: find.text(label)),
          findsNothing,
        );
      }
      await tester.tap(find.widgetWithText(ListTile, 'My Activity'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.byType(MyActivityPage), findsOneWidget);
      await tester.tap(find.byTooltip('Back').first);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      await tester.scrollUntilVisible(find.text('Open Explore'), 160);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.widgetWithText(TextButton, 'Open Explore'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.byType(ExplorePage), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Marketplace'), 180);
      expect(find.text('Private ride'), findsOneWidget);
      expect(find.text('Carpool'), findsOneWidget);
      expect(find.text('Delivery'), findsOneWidget);
      expect(find.text('Marketplace'), findsOneWidget);
      final home = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Home'),
      );
      await tester.tap(home);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.byType(HomeActionPanel), findsOneWidget);
      expect(tester.takeException(), isNull);
      debugPrint(
        'HOME_EXPLORE_PASS: Home activity/resume and Explore service browsing have distinct working routes',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
