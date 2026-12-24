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
    expect(find.text('OK'), findsNothing);
    expect(find.textContaining('Tap outside'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    await second;
    await tester.pumpAndSettle();
    expect(find.text('Trip completed'), findsNothing);
  });
  testWidgets('success timer cannot dismiss a replacement error', (tester) async {
    await tester.pumpWidget(MaterialApp(
      navigatorKey: appNavigatorKey,
      home: const Scaffold(body: Text('Transport')),
    ));
    final success = AppOverlay.success('Saved');
    await tester.pump(const Duration(milliseconds: 500));
    final error = AppOverlay.error('Upload failed', 'Check your connection and try again.');
    await success;
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Upload failed'), findsOneWidget);
    expect(find.textContaining('Tap outside'), findsNothing);
    expect(find.text('OK'), findsNothing);
    await tester.pump(const Duration(seconds: 7));
    await error;
    await tester.pumpAndSettle();
    expect(find.text('Upload failed'), findsNothing);
  });

  testWidgets('success closes after one second and resolves its awaiting caller', (tester) async {
    await tester.pumpWidget(MaterialApp(
      navigatorKey: appNavigatorKey,
      home: const Scaffold(body: Text('Home')),
    ));
    var closed = false;
    AppOverlay.success('Saved', 'Your changes have been saved.').then((_) => closed = true);
    await tester.pump(const Duration(milliseconds: 999));
    expect(closed, isFalse);
    expect(find.text('Saved'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(closed, isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsNothing);
  });

}
