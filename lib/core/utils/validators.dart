/// URL and input validation used before a source is trusted.
class Validators {
  const Validators._();

  static final RegExp _scheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://');
  static final RegExp _http = RegExp(r'^https?://', caseSensitive: false);

  static bool isHttpUrl(String value) {
    final Uri? uri = Uri.tryParse(value.trim());
    if (uri == null) {
      return false;
    }
    return _http.hasMatch(value.trim()) && uri.host.isNotEmpty;
  }

  static bool hasScheme(String value) => _scheme.hasMatch(value.trim());

  /// Rejects script-capable or non-network schemes before any request is made.
  static bool isSafeRemoteUrl(String value) {
    if (!isHttpUrl(value)) {
      return false;
    }
    final Uri uri = Uri.parse(value.trim());
    if (uri.host.isEmpty || uri.host.contains(' ')) {
      return false;
    }
    const List<String> blockedHosts = <String>['localhost', '127.0.0.1', '0.0.0.0', '[::1]'];
    if (blockedHosts.contains(uri.host.toLowerCase())) {
      return false;
    }
    return true;
  }

  static String? youtubeVideoId(String value) {
    final String trimmed = value.trim();
    final Uri? uri = Uri.tryParse(trimmed);
    if (uri != null && uri.host.isNotEmpty) {
      final String host = uri.host.toLowerCase();
      if (host.endsWith('youtube.com') || host.endsWith('youtu.be')) {
        if (host.startsWith('youtu.be')) {
          final String id = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
          return _validId(id) ? id : null;
        }
        final String? v = uri.queryParameters['v'];
        if (v != null && _validId(v)) {
          return v;
        }
        if (uri.pathSegments.length >= 2) {
          final String first = uri.pathSegments.first;
          if (first == 'embed' || first == 'shorts' || first == 'live' || first == 'v') {
            final String id = uri.pathSegments[1];
            return _validId(id) ? id : null;
          }
        }
      }
      return null;
    }
    return _validId(trimmed) ? trimmed : null;
  }

  static String? youtubePlaylistId(String value) {
    final Uri? uri = Uri.tryParse(value.trim());
    if (uri == null) {
      return null;
    }
    final String? list = uri.queryParameters['list'];
    if (list != null && list.isNotEmpty) {
      return list;
    }
    return null;
  }

  static bool _validId(String id) => RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id);

  static String? requiredText(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'required';
    }
    return null;
  }

  static String extensionOf(String pathOrUrl) {
    final String cleaned = pathOrUrl.split('?').first.split('#').first;
    final int slash = cleaned.lastIndexOf('/');
    final int dot = cleaned.lastIndexOf('.');
    if (dot < 0 || dot < slash || dot == cleaned.length - 1) {
      return '';
    }
    return cleaned.substring(dot + 1).toLowerCase();
  }
}
