import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/localization/app_localizations.dart';

/// The delete actions delete the file from the phone. The copy said "remove from
/// list" and "remove from the library" while the code deleted bytes, so a user
/// who agreed to one thing lost the other. The words and the code have to agree.
void main() {
  test('both delete actions say the file goes, in both languages', () {
    for (final AppLocalizations l10n in <AppLocalizations>[
      const AppLocalizations(Locale('ar')),
      const AppLocalizations(Locale('en')),
    ]) {
      for (final String key in <String>['downloads.remove', 'library.deleteConfirm']) {
        final String copy = l10n.t(key).toLowerCase();
        expect(
          copy.contains('ملف') || copy.contains('file'),
          isTrue,
          reason: '$key must say the file is deleted, because the code deletes it: "$copy"',
        );
      }
    }
  });
}
