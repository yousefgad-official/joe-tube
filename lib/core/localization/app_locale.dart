import 'package:flutter/widgets.dart';

import 'app_localizations.dart';

/// The interface language, for the code that has no [BuildContext].
///
/// A provider that builds an error sentence, or a formatter that says "3 min
/// ago", cannot ask the widget tree. They read the language the app is drawn in
/// from here instead, so a sentence can never come out in Arabic inside an
/// English interface. The app keeps this in step with the saved setting.
class AppLocale {
  const AppLocale._();

  static String code = 'ar';

  static AppLocalizations get strings => AppLocalizations(Locale(code));

  static String t(String key) => strings.t(key);

  static String n(String key, Map<String, Object> values) => strings.n(key, values);
}
