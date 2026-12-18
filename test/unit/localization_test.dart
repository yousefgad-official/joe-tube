import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/localization/app_localizations.dart';

void main() {
  group('AppLocalizations', () {
    test('Arabic is RTL and English is LTR', () {
      expect(const AppLocalizations(Locale('ar')).direction, TextDirection.rtl);
      expect(const AppLocalizations(Locale('en')).direction, TextDirection.ltr);
      expect(const AppLocalizations(Locale('ar')).isArabic, isTrue);
    });

    test('every key resolves in both languages', () {
      const AppLocalizations ar = AppLocalizations(Locale('ar'));
      const AppLocalizations en = AppLocalizations(Locale('en'));
      // The whole table, not a hand-picked sample: a new key with only an
      // English string used to pass this test unnoticed.
      for (final String key in AppLocalizations.allKeys) {
        expect(ar.t(key), isNot(key), reason: 'missing Arabic for $key');
        expect(en.t(key), isNot(key), reason: 'missing English for $key');
        // Some entries are deliberately identical (a brand name, a format).
        expect(ar.t(key).trim(), isNotEmpty, reason: '$key is empty in Arabic');
      }
    });

    test('interpolation replaces named placeholders', () {
      const AppLocalizations en = AppLocalizations(Locale('en'));
      expect(
        en.n('playlists.items', <String, Object>{'count': 4}),
        contains('4'),
      );
    });

    test('unknown keys fall back to the key itself', () {
      expect(const AppLocalizations(Locale('ar')).t('no.such.key'), 'no.such.key');
    });
  });
}
