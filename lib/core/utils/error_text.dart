import '../localization/app_locale.dart';

/// Turns a raw tool failure into a short sentence a person can act on.
///
/// The technical text is never thrown away: it goes to the details view, so the
/// screen says "the network is unreachable" instead of printing a stack trace.
class ErrorText {
  const ErrorText._();

  /// Maps a code the data layer stores into a sentence, and leaves anything
  /// that is already a sentence alone.
  static String code(String raw) {
    switch (raw) {
      case 'wifi_waiting':
        return AppLocale.t('error.wifiWaiting');
      case 'wifi_unknown':
        return AppLocale.t('error.wifiUnknown');
      default:
        return raw;
    }
  }

  /// A short Arabic message for a yt-dlp or network failure.
  static String friendly(Object error) {
    final String raw = error.toString().toLowerCase();
    if (raw == 'wifi_waiting') {
      return AppLocale.t('error.wifiWaiting');
    }
    if (raw == 'wifi_unknown') {
      return AppLocale.t('error.wifiUnknown');
    }
    // A player call that never answered: the file may be fine, the app just
    // stopped waiting, and saying so is better than a grey screen.
    if (raw.contains('timeout') || raw.contains('did not answer') || raw.contains('timed out')) {
      return AppLocale.t('error.timeout');
    }
    if (raw.contains('network is unreachable') || raw.contains('errno 101')) {
      return AppLocale.t('error.offline');
    }
    // Only the real phrase: "bot" alone also matches words like "both" and
    // "robot", which would tell people to sign in for no reason.
    if (raw.contains('sign in to confirm') || raw.contains('not a bot')) {
      return AppLocale.t('error.youtubeBot');
    }
    if (raw.contains('empty media response') ||
        raw.contains('cookies') ||
        raw.contains('login required') ||
        raw.contains('log in') ||
        raw.contains('private')) {
      return AppLocale.t('error.loginRequired');
    }
    // The extractor hands over a URL and YouTube answers 403 to it: the video
    // exists, this build cannot mint the token the link needs. Saying that is
    // the difference between "the app is broken" and "this link was refused".
    if (raw.contains('refused:') || raw.contains('refused the media url')) {
      return AppLocale.t('error.streamRefused');
    }
    if (raw.contains('unexpected response from webpage') ||
        raw.contains('unable to extract webpage') ||
        raw.contains('http error 403')) {
      return AppLocale.t('error.geoBlocked');
    }
    if (raw.contains('timed out') || raw.contains('timeout')) {
      return AppLocale.t('error.timeout');
    }
    if (raw.contains('unable to download') || raw.contains('http error 5')) {
      return AppLocale.t('error.server');
    }
    // A decoder that refuses the stream looks exactly like a network failure
    // from the outside; the words in the exception are the only thing that
    // tells them apart.
    if (raw.contains('decoder') || raw.contains('codec') || raw.contains('unsupported format')) {
      return AppLocale.t('error.codecUnsupported');
    }
    // A path the app itself could not open is a local problem, not a dead
    // link: the file was deleted or moved out from under the library.
    if (raw.contains('cannot open file') || raw.contains('file not found') || raw.contains('errno = 2')) {
      return AppLocale.t('error.fileMissing');
    }
    if (raw.contains('no such file') || raw.contains('not found')) {
      return AppLocale.t('error.notFound');
    }
    return AppLocale.t('error.generic');
  }
}
