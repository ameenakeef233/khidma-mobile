import 'package:flutter_test/flutter_test.dart';
import 'package:fyptest/widgets/trip_ui.dart';
void main() {
  test('UTC departure displays the same local time as posting', () {
    final selected = DateTime(2026, 3, 1, 18, 42);
    expect(fmtDateTime(selected.toUtc()), '1 Mar · 6:42 PM');
  });
  test('midnight and noon use English month names and correct periods', () {
    expect(fmtDateTime(DateTime(2026, 8, 1, 0, 5).toUtc()), '1 Aug · 12:05 AM');
    expect(fmtDateTime(DateTime(2026, 12, 1, 12).toUtc()), '1 Dec · 12:00 PM');
  });
}
