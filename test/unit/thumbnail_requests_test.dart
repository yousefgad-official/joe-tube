import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The client asked for "disable thumbnail network requests", not "hide the
/// pictures": with no-thumbnails or data saver on, no request may leave the
/// app. One place decides that, so every list has to go through it.
void main() {
  test('every network image goes through NetworkThumbnail', () {
    final List<String> offenders = <String>[];
    for (final FileSystemEntity entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) {
        continue;
      }
      if (entity.path.endsWith('widgets/media_thumbnail.dart')) {
        continue;
      }
      final String source = entity.readAsStringSync();
      if (source.contains('Image.network') || source.contains('NetworkImage(')) {
        offenders.add(entity.path);
      }
    }
    expect(offenders, isEmpty,
        reason: 'these files fetch a picture without asking the setting first: $offenders');
  });

  test('the setting is off by default, so a missing scope fetches nothing', () {
    final String source =
        File('lib/presentation/widgets/media_thumbnail.dart').readAsStringSync();
    expect(source, contains('catch (_) {\n      return false;'));
    expect(source.contains('if (url.isEmpty || !allowed(context))'), isTrue,
        reason: 'the placeholder branch has to run before any Image is built');
  });
}
