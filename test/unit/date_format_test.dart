import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:joetube/core/utils/formatters.dart';

/// Dates are rendered in the user's language. Arabic month names need intl's
/// locale data loaded first, which the app does at start-up; without it the
/// first Arabic date throws instead of printing.
void main() {
  setUpAll(() async {
    await initializeDateFormatting();
  });

  test('an Arabic date formats without throwing', () {
    final String value = Formatters.date(DateTime(2026, 12, 18), 'ar');
    expect(value, isNotEmpty);
    expect(value, contains('2026'));
  });

  test('an English date formats without throwing', () {
    final String value = Formatters.date(DateTime(2026, 12, 18), 'en');
    expect(value, contains('2026'));
  });

  test('relative time reads as Arabic for a fresh timestamp', () {
    expect(Formatters.relative(DateTime.now(), 'ar'), 'الآن');
  });
}
