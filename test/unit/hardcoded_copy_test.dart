import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The client asked for one source for user-visible copy. These are the screens
/// that have been moved over; the list grows as the rest of the presentation
/// layer is converted, and a file on it may never go back to a literal.
const List<String> cleaned = <String>[
  'lib/presentation/widgets/failure_state.dart',
  'lib/presentation/screens/reels/reels_screen.dart',
  'lib/presentation/screens/search/search_screen.dart',
];

void main() {
  final RegExp arabic = RegExp(r'[\u0600-\u06FF]');

  test('a cleaned screen carries no Arabic literal in its code', () {
    final List<String> offenders = <String>[];
    for (final String path in cleaned) {
      final File file = File(path);
      expect(file.existsSync(), isTrue, reason: '$path is missing');
      final List<String> lines = file.readAsLinesSync();
      for (int i = 0; i < lines.length; i++) {
        final String line = lines[i].trim();
        // Comments and doc lines may explain in Arabic; only code counts.
        if (line.startsWith('//') || line.startsWith('///') || line.startsWith('*')) {
          continue;
        }
        final int quote = line.indexOf("'");
        if (quote < 0 || !arabic.hasMatch(line.substring(quote))) {
          continue;
        }
        offenders.add('$path:${i + 1}: $line');
      }
    }
    expect(offenders, isEmpty, reason: 'move these into lib/core/localization/app_localizations.dart');
  });

  test('the search screen reads its dialog words from the shared table', () {
    final String source = File('lib/presentation/screens/search/search_screen.dart').readAsStringSync();
    expect(source, contains("l10n.t('common.details')"));
    expect(source, contains("l10n.t('common.close')"));
  });
}
