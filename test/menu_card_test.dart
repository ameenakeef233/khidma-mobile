import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/widgets/khidma_design.dart';

void main() {
  testWidgets('profile menu tiles render and remain tappable on decorated cards', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: KhidmaMenuCard(
      child: Column(children: [
        ListTile(title: const Text('My Activity'), onTap: () => tapped = true),
        const Divider(),
        ListTile(title: const Text('Inbox'), onTap: () {}),
      ]),
    ))));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('My Activity'));
    await tester.pump();
    expect(tapped, isTrue);
    expect(tester.takeException(), isNull);
  });
}
