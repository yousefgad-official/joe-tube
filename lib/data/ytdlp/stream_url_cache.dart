/// Remembers the stream URL a search result resolved to.
///
/// Every play of a result used to run yt-dlp again: ten to seventy-five seconds
/// for a link the app had already resolved a moment before. A resolved URL is
/// valid for about an hour, so it is kept that long and no longer.
class StreamUrlCache {
  StreamUrlCache({this.ttl = const Duration(hours: 1)});

  /// One cache for the whole app.
  static final StreamUrlCache instance = StreamUrlCache();

  final Duration ttl;
  final Map<String, _Entry> _entries = <String, _Entry>{};

  String? read(String key) {
    final _Entry? entry = _entries[key];
    if (entry == null) {
      return null;
    }
    if (DateTime.now().difference(entry.at) > ttl) {
      _entries.remove(key);
      return null;
    }
    return entry.url;
  }

  /// The headers yt-dlp negotiated for the cached URL. A URL on its own is not
  /// playable: YouTube answers a request without these with 403, so replaying a
  /// cached URL without them was a player that opened on nothing.
  Map<String, String> headersFor(String key) {
    final _Entry? entry = _entries[key];
    if (entry == null) {
      return const <String, String>{};
    }
    if (DateTime.now().difference(entry.at) > ttl) {
      _entries.remove(key);
      return const <String, String>{};
    }
    return entry.headers;
  }

  void write(String key, String url, {Map<String, String> headers = const <String, String>{}}) {
    if (key.isEmpty || url.isEmpty) {
      return;
    }
    _entries[key] = _Entry(url: url, at: DateTime.now(), headers: headers);
  }

  void clear() => _entries.clear();
}

class _Entry {
  const _Entry({required this.url, required this.at, this.headers = const <String, String>{}});

  final String url;
  final DateTime at;
  final Map<String, String> headers;
}
