import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The client asked for one source for user-visible copy: an Arabic sentence
/// written into the code shows up as Arabic inside an English interface.
///
/// This sweeps every file under lib/, so the number reported is a real number
/// and not a claim about three screens. The only escapes are deliberate and
/// visible: a `copy: not-ui` marker with its reason, on the line or at the top
/// of the file. A marker is a decision someone made, not an accident.
void main() {
  final RegExp arabic = RegExp(r'[\u0600-\u06FF]');

  bool exempt(List<String> lines, int index) {
    if (lines[index].contains('copy: not-ui')) {
      return true;
    }
    // The marker may sit anywhere in the file's leading comment block.
    for (int i = 0; i < lines.length && i < 15; i++) {
      if (lines[i].contains('copy: not-ui')) {
        return true;
      }
      if (!lines[i].trimLeft().startsWith('//')) {
        break;
      }
    }
    return false;
  }

  test('no Arabic sentence is written into the code under lib/', () {
    final List<String> offenders = <String>[];
    int files = 0;
    for (final FileSystemEntity entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) {
        continue;
      }
      files++;
      final List<String> lines = entity.readAsLinesSync();
      for (int i = 0; i < lines.length; i++) {
        final String line = lines[i].trim();
        if (line.startsWith('//') || line.startsWith('*')) {
          continue;
        }
        final int quote = line.indexOf("'");
        if (quote < 0 || !arabic.hasMatch(line.substring(quote))) {
          continue;
        }
        if (exempt(lines, i)) {
          continue;
        }
        offenders.add('${entity.path}:${i + 1}: $line');
      }
    }
    expect(files, greaterThan(50), reason: 'the sweep must really be walking lib/');
    expect(offenders, isEmpty, reason: 'move these into lib/core/localization/app_localizations.dart');
  });

  test('the exemptions are a short, deliberate list', () {
    final List<String> marked = <String>[];
    for (final FileSystemEntity entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) {
        continue;
      }
      if (entity.readAsStringSync().contains('copy: not-ui')) {
        marked.add(entity.path);
      }
    }
    expect(marked, isNotEmpty);
    expect(marked.length, lessThanOrEqualTo(4), reason: 'a growing exemption list means the sweep is being dodged');
  });
}
