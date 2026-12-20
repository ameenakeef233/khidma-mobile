import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/pages/explore_page.dart';
import 'package:fyptest/widgets/khidma_theme.dart';
import 'package:fyptest/widgets/service_state.dart';

void main() {
  testWidgets(
    'failed reads recover without resubscribing on a parent rebuild',
    (tester) async {
      var reads = 0;
      var rebuild = 0;
      late StateSetter change;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              change = setState;
              return Scaffold(
                body: Column(
                  children: [
                    Text('$rebuild'),
                    RecoverableStreamBuilder<int>(
                      createStream: () {
                        reads++;
                        return reads == 1
                            ? Stream.error(StateError('offline'))
                            : Stream.value(7);
                      },
                      builder: (context, snapshot) =>
                          Text('Loaded ${snapshot.data ?? 0}'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Unable to load'), findsOneWidget);
      expect(reads, 1);
      change(() => rebuild++);
      await tester.pump();
      expect(reads, 1);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.text('Loaded 7'), findsOneWidget);
      expect(find.text('Unable to load'), findsNothing);
    },
  );

  testWidgets('nested service has a working return path', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: ServiceBackButton()),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    expect(find.byTooltip('Back'), findsNothing);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
  });

  for (final size in [
    const Size(320, 700),
    const Size(390, 844),
    const Size(820, 1180),
  ]) {
    testWidgets(
      'Explore fits $size with large text and keeps all services reachable',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: KhidmaTheme.light(),
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(1.4),
              ),
              child: const ExplorePage(),
            ),
          ),
        );
        expect(find.text('Explore'), findsOneWidget);
        expect(tester.widget<AppBar>(find.byType(AppBar)).centerTitle, true);
        expect(find.text('Campus Live Radar'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Rides'), 120);
        expect(find.widgetWithText(ActionChip, 'Rides'), findsOneWidget);
        expect(find.widgetWithText(ActionChip, 'For sale'), findsOneWidget);
        expect(find.widgetWithText(ActionChip, 'Food spots'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Marketplace'), 220);
        expect(find.text('Marketplace'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
