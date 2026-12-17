import 'dart:async';

import 'package:flutter/services.dart';

/// Age ceiling above which a video is treated as adult content. yt-dlp reports
/// YouTube's own age restriction through `age_limit`, so this is the app's main
/// server-free signal for adult material.
const int kAdultAgeLimit = 18;

/// Server-free adult-content filter.
///
/// It does three things, all locally:
///  * blocks links whose host matches the bundled domain list (also matching
///    subdomains), before analysis, playback or download;
///  * drops search results and extracted videos whose `age_limit` is adult;
///  * reports the same verdict for downloads, because they go through the same
///    gate as playback.
///
/// It is on unless the user deliberately turns it off in Settings, and the
/// list can be extended at runtime from a plain-text URL.
class ContentFilter {
  ContentFilter._();

  static final ContentFilter instance = ContentFilter._();

  static const String _assetPath = 'assets/filter/blocked_domains.txt';

  final Set<String> _blocked = <String>{};
  bool _loaded = false;
  bool _enabled = true;

  bool get isEnabled => _enabled;
  bool get isLoaded => _loaded;
  int get blockedDomainCount => _blocked.length;

  /// Only a deliberate call from the settings confirmation flow should reach
  /// this. Everything else in the app treats the filter as always on.
  void setEnabled(bool enabled) {
    _enabled = enabled;
  }

  Future<void> load({String? extraListText}) async {
    if (!_loaded) {
      try {
        final String raw = await rootBundle.loadString(_assetPath);
        _addAll(raw);
      } catch (_) {
        // A missing asset must not break the app; the list is additive.
      }
      _loaded = true;
    }
    if (extraListText != null && extraListText.isNotEmpty) {
      _addAll(extraListText);
    }
  }

  void _addAll(String raw) {
    for (final String line in raw.split('\n')) {
      final String value = line.trim().toLowerCase();
      if (value.isEmpty || value.startsWith('#')) {
        continue;
      }
      _blocked.add(value);
    }
  }

  /// True when [url] points at a blocked host. Subdomains of a blocked host are
  /// blocked too, so `m.example.com` is caught by `example.com`.
  bool isBlockedUrl(String url) {
    if (!_enabled) {
      return false;
    }
    final String host = _hostOf(url);
    if (host.isEmpty) {
      return false;
    }
    if (_blocked.contains(host)) {
      return true;
    }
    for (final String domain in _blocked) {
      if (host.endsWith('.$domain')) {
        return true;
      }
    }
    return false;
  }

  bool allowsAge(int ageLimit) => !_enabled || ageLimit < kAdultAgeLimit;

  /// The single gate the UI should call before showing, playing or downloading.
  bool allowsVideo({required String webpageUrl, required int ageLimit}) {
    if (!_enabled) {
      return true;
    }
    return !isBlockedUrl(webpageUrl) && allowsAge(ageLimit);
  }

  String _hostOf(String url) {
    final Uri? uri = Uri.tryParse(url.trim());
    if (uri == null) {
      return '';
    }
    return uri.host.toLowerCase();
  }
}
