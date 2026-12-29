import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/pages/register_driver_page.dart';
import 'package:fyptest/widgets/khidma_theme.dart';

void main() {
  for (final theme in [KhidmaTheme.light(), KhidmaTheme.dark()]) {
    testWidgets(
      'driver application requires a photo in ${theme.brightness.name} mode',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(theme: theme, home: const RegisterDriverPage()),
        );
        for (final (label, value) in [
          ('Make and model', 'Perodua Myvi'),
          ('Plate number', 'ABC 1234'),
          ('Phone number', '0123456789'),
        ]) {
          final field = find.widgetWithText(TextFormField, label);
          await tester.ensureVisible(field);
          await tester.enterText(field, value);
        }
        final submit = find.widgetWithText(FilledButton, 'Submit application');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(find.text('Add a clear photo of your vehicle.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
