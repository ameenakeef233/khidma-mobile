import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/widgets/trip_ui.dart';

void main() {
  for (final entry in <(int, int, double)>[
    (2, 4, 0.5),
    (0, 0, 0),
    (-1, 4, 0),
    (5, 4, 1),
  ]) {
    testWidgets('seat meter handles ${entry.$1}/${entry.$2}', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SeatMeter(joined: entry.$1, total: entry.$2),
          ),
        ),
      );
      final indicator = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(indicator.value, entry.$3);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('status chip displays readable journey status', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: StatusChip('in_progress'))),
    );
    expect(find.text('In progress'), findsOneWidget);
    expect(find.text('in_progress'), findsNothing);
  });
}
