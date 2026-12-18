import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/constants/app_constants.dart';
import 'package:joetube/core/localization/app_localizations.dart';

/// These tests hold the rules the client stated as rules, not preferences: the
/// credit line word for word, one copy of every string, and no build or version
/// information anywhere the user can see.
void main() {
  group('credit line', () {
    test('is the exact wording the client asked for', () {
      expect(AppConstants.creditLine, 'Programmed by Eng. Youssef Gad');
    });

    test('exists once: the settings screen reads the constant', () {
      final String source = File('lib/presentation/screens/settings/settings_screen.dart').readAsStringSync();
      expect(source, contains('AppConstants.creditLine'));
      expect(source.contains("'Programmed by Eng. Youssef Gad'"), isFalse,
          reason: 'the credit line must not be copied into the screen');
    });
  });

  group('one source for user-visible copy', () {
    test('every key the UI uses exists in both languages', () {
      const AppLocalizations ar = AppLocalizations(Locale('ar'));
      const AppLocalizations en = AppLocalizations(Locale('en'));
      final Set<String> used = <String>{};
      for (final FileSystemEntity entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) {
          continue;
        }
        final String source = entity.readAsStringSync();
        // Both lookups: a key reached through n() with placeholders counts too.
        for (final RegExpMatch match
            in RegExp(r"\.(?:t|n)\('([a-z0-9_.]+)'").allMatches(source)) {
          used.add(match.group(1)!);
        }
      }
      expect(used, isNotEmpty);
      for (final String key in used) {
        expect(ar.t(key), isNot(key), reason: 'missing Arabic for $key');
        expect(en.t(key), isNot(key), reason: 'missing English for $key');
      }
    });
  });

  group('no build or version information in the interface', () {
    test('the presentation layer never reads the version constants', () {
      final List<String> offenders = <String>[];
      for (final FileSystemEntity entity in Directory('lib/presentation').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) {
          continue;
        }
        final String source = entity.readAsStringSync();
        for (final String needle in <String>[
          'AppConstants.version',
          'AppConstants.buildNumber',
          'AppConstants.releaseName',
          'packageInfo',
        ]) {
          if (source.contains(needle)) {
            offenders.add('${entity.path}: $needle');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join(', '));
    });
  });

  group('no leftover work markers', () {
    test('lib, tools and the Android sources carry no TODO or FIXME', () {
      final List<String> offenders = <String>[];
      for (final String root in <String>['lib', 'tools', 'android/app/src/main/kotlin']) {
        for (final FileSystemEntity entity in Directory(root).listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart') && !entity.path.endsWith('.py') &&
              !entity.path.endsWith('.kt')) {
            continue;
          }
          final List<String> lines = entity.readAsLinesSync();
          for (int i = 0; i < lines.length; i++) {
            final String line = lines[i];
            if (RegExp(r'\b(TODO|FIXME|XXX|HACK)\b').hasMatch(line)) {
              offenders.add('${entity.path}:${i + 1}');
            }
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join(', '));
    });
  });

  group('native download concurrency', () {
    test('the bridge runs a small fixed pool, not one thread for everything', () {
      final String bridge =
          File('android/app/src/main/kotlin/com/joetube/app/YtdlpBridge.kt').readAsStringSync();
      expect(
        bridge,
        contains('DEFAULT_DOWNLOAD_THREADS = ${AppConstants.nativeDownloadConcurrency}'),
        reason: 'the download pool size must match the constant the app documents',
      );
      expect(bridge, contains('downloadPool = Executors.newFixedThreadPool'));
      expect(bridge, contains('downloadPool.execute'));
    });
  });

  group('download notifications', () {
    test('are rendered off the main thread and capped to a few at a time', () {
      final String service =
          File('android/app/src/main/kotlin/com/joetube/app/DownloadService.kt').readAsStringSync();
      expect(service, contains('HandlerThread'));
      expect(service, contains('workerHandler?.post'));
      expect(service, contains('MAX_INDIVIDUAL_NOTIFICATIONS = 3'));
      expect(service.contains('manager.cancelAll()'), isFalse,
          reason: 'cancelAll also removes notifications this service does not own');
    });
  });

  group('download concurrency ceiling', () {
    test('the native bridge caps the pool at the documented maximum', () {
      final String bridge =
          File('android/app/src/main/kotlin/com/joetube/app/YtdlpBridge.kt').readAsStringSync();
      expect(
        bridge,
        contains('MAX_DOWNLOAD_THREADS = ${AppConstants.maxSimultaneousDownloads}'),
        reason: 'the hard ceiling must match the constant the screen explains',
      );
      expect(bridge, contains('coerceIn(1, MAX_DOWNLOAD_THREADS)'));
    });
  });
}
