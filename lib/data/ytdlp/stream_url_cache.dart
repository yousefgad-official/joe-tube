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

  void write(String key, String url) {
    if (key.isEmpty || url.isEmpty) {
      return;
    }
    _entries[key] = _Entry(url: url, at: DateTime.now());
  }

  void clear() => _entries.clear();
}

class _Entry {
  const _Entry({required this.url, required this.at});

  final String url;
  final DateTime at;
}
