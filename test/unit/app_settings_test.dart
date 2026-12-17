import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/domain/entities/app_settings.dart';

void main() {
  group('AppSettings', () {
    test('defaults are dark and Arabic first', () {
      const AppSettings settings = AppSettings();
      expect(settings.themeMode, 'dark');
      expect(settings.localeCode, 'ar');
      expect(settings.thumbnailsAllowed, isTrue);
    });

    test('round trips through the key/value map', () {
      const AppSettings original = AppSettings(
        themeMode: 'light',
        localeCode: 'en',
        hideThumbnails: true,
        concurrentDownloads: 5,
        speedLimitKbps: 2000,
        equalizerBands: <double>[1, 2, 3, 4, 5],
      );
      final AppSettings restored = AppSettings.fromMap(original.toMap());
      expect(restored.themeMode, 'light');
      expect(restored.localeCode, 'en');
      expect(restored.hideThumbnails, isTrue);
      expect(restored.concurrentDownloads, 5);
      expect(restored.speedLimitKbps, 2000);
      expect(restored.equalizerBands, <double>[1, 2, 3, 4, 5]);
    });

    test('data saver also disables thumbnails', () {
      const AppSettings settings = AppSettings(dataSaver: true);
      expect(settings.thumbnailsAllowed, isFalse);
    });

    test('unknown keys fall back to defaults', () {
      final AppSettings settings = AppSettings.fromMap(<String, String>{'concurrentDownloads': 'not a number'});
      expect(settings.concurrentDownloads, 3);
    });
  });
}
