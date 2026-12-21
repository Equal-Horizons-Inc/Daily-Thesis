import 'package:daily_thesis/utils/display_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formats local dates with padded month and day', () {
    expect(formatDisplayDate(DateTime(2026, 1, 5)), '01/05/2026');
    expect(formatDisplayDate(DateTime(2026, 12, 21)), '12/21/2026');
  });
}
