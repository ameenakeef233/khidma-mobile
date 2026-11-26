import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/widgets/app_overlay.dart';

void main() {
  testWidgets('failed operation removes loading overlay', (tester) async {
    await tester.pumpWidget(MaterialApp(
      navigatorKey: appNavigatorKey,
      home: const Scaffold(body: Text('Transport')),
    ));
    final pending = Completer<void>();
    final operation = AppOverlay.run('Booking...', () => pending.future);
    final assertion = expectLater(operation, throwsStateError);
    await tester.pump();
    expect(find.text('Booking...'), findsOneWidget);
    pending.completeError(StateError('Offline'));
    await assertion;
    await tester.pumpAndSettle();
    expect(find.text('Booking...'), findsNothing);
    expect(find.text('Transport'), findsOneWidget);
  });

  testWidgets('replacement alert resolves previous alert and dismisses cleanly', (tester) async {
    await tester.pumpWidget(MaterialApp(
      navigatorKey: appNavigatorKey,
      home: const Scaffold(body: Text('Transport')),
    ));
    final first = AppOverlay.success('Trip started');
    await tester.pumpAndSettle();
    final second = AppOverlay.success('Trip completed');
    await first;
    await tester.pumpAndSettle();
    expect(find.text('Trip started'), findsNothing);
    expect(find.text('Trip completed'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await second;
    await tester.pumpAndSettle();
    expect(find.text('Trip completed'), findsNothing);
  });
}
