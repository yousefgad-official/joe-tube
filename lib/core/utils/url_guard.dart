/// One rule for "is this something yt-dlp may be pointed at?".
///
/// yt-dlp reads its arguments in order, so a string that starts with `-` is an
/// option, not a link: `--exec=...` would run a command on the user's machine.
/// Everything that reaches yt-dlp goes through here first, and every argument
/// list also passes `--` before the link so a hostile string cannot be read as
/// an option even if this check is ever loosened.
class UrlGuard {
  const UrlGuard._();

  static const Set<String> _allowedSchemes = <String>{'http', 'https'};

  static bool isAllowed(String value) {
    final String trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.startsWith('-')) {
      return false;
    }
    final Uri? uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return false;
    }
    return _allowedSchemes.contains(uri.scheme.toLowerCase());
  }

  /// Returns the link, or throws with a message the caller can show.
  static String requireAllowed(String value) {
    if (!isAllowed(value)) {
      throw ArgumentError.value(
        value,
        'url',
        'Only http and https links are accepted',
      );
    }
    return value.trim();
  }
}
