import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/formatters.dart';

/// Sizes carry a left-to-right mark so Arabic keeps "0 B" in that order;
/// the assertions below compare the readable text.
String _plain(String text) => text.replaceAll('\u200E', '');

void main() {
  group('Formatters', () {
    test('bytes scales units', () {
      expect(_plain(Formatters.bytes(0)), '0 B');
      expect(_plain(Formatters.bytes(999)), '999 B');
      expect(_plain(Formatters.bytes(1024)), '1.0 KB');
      expect(_plain(Formatters.bytes(1536)), '1.5 KB');
      expect(_plain(Formatters.bytes(5 * 1024 * 1024)), '5.0 MB');
      expect(Formatters.bytes(null), '--');
    });

    test('duration formats hours and minutes', () {
      expect(Formatters.duration(const Duration(seconds: 45)), '0:45');
      expect(Formatters.duration(const Duration(minutes: 2, seconds: 5)), '2:05');
      expect(Formatters.duration(const Duration(hours: 1, minutes: 3, seconds: 9)), '1:03:09');
    });

    test('speed and remaining handle empty values', () {
      expect(_plain(Formatters.speed(0)), '--');
      expect(_plain(Formatters.speed(2048)), '2.0 KB/s');
      expect(Formatters.remaining(Duration.zero), '--');
      expect(Formatters.remaining(const Duration(seconds: 30)), '30s');
      expect(Formatters.remaining(const Duration(minutes: 3, seconds: 4)), '3m 4s');
    });

    test('durationFromMs tolerates null', () {
      expect(Formatters.durationFromMs(null), '--:--');
      expect(Formatters.durationFromMs(61000), '1:01');
    });
  });

  test('a size keeps its number before its unit in Arabic', () {
    // "0 B" was drawn as "B0" because Arabic runs right to left and nothing
    // told the renderer that the value reads left to right.
    for (final int value in <int>[0, 512, 2048, 5 * 1024 * 1024]) {
      final String text = Formatters.bytes(value);
      expect(text.codeUnitAt(0), 0x200E, reason: 'missing the left-to-right mark in "$text"');
      expect(text, matches(RegExp(r'^\u200E[0-9.]+ [A-Z]+$')));
    }
  });
}
