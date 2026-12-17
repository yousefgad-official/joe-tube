import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/formatters.dart';

void main() {
  group('Formatters', () {
    test('bytes scales units', () {
      expect(Formatters.bytes(0), '0 B');
      expect(Formatters.bytes(999), '999 B');
      expect(Formatters.bytes(1024), '1.0 KB');
      expect(Formatters.bytes(1536), '1.5 KB');
      expect(Formatters.bytes(5 * 1024 * 1024), '5.0 MB');
      expect(Formatters.bytes(null), '--');
    });

    test('duration formats hours and minutes', () {
      expect(Formatters.duration(const Duration(seconds: 45)), '0:45');
      expect(Formatters.duration(const Duration(minutes: 2, seconds: 5)), '2:05');
      expect(Formatters.duration(const Duration(hours: 1, minutes: 3, seconds: 9)), '1:03:09');
    });

    test('speed and remaining handle empty values', () {
      expect(Formatters.speed(0), '--');
      expect(Formatters.speed(2048), '2.0 KB/s');
      expect(Formatters.remaining(Duration.zero), '--');
      expect(Formatters.remaining(const Duration(seconds: 30)), '30s');
      expect(Formatters.remaining(const Duration(minutes: 3, seconds: 4)), '3m 4s');
    });

    test('durationFromMs tolerates null', () {
      expect(Formatters.durationFromMs(null), '--:--');
      expect(Formatters.durationFromMs(61000), '1:01');
    });
  });
}
