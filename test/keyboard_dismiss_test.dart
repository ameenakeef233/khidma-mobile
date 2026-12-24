import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/widgets/keyboard_dismiss.dart';

void main() {
  testWidgets('touch outside dismisses input, retains button taps and field switching', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(platform: TargetPlatform.iOS),
      builder: (_, child) => KeyboardDismiss(child: child!),
      home: Scaffold(body: Column(children: [
        const TextField(key: ValueKey('first')),
        const TextField(key: ValueKey('second')),
        TextButton(onPressed: () => taps++, child: const Text('Action')),
        const SizedBox(height: 100, width: double.infinity, child: Text('Outside')),
      ])),
    ));
    await tester.tap(find.byKey(const ValueKey('first')));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.text('Outside'));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(find.byKey(const ValueKey('first')));
    await tester.tap(find.byKey(const ValueKey('second')));
    await tester.enterText(find.byKey(const ValueKey('second')), 'Still typing');
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.text('Action'));
    await tester.pump();
    expect(taps, 1);
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
