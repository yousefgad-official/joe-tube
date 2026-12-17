import 'package:flutter/foundation.dart';

import '../../core/filter/content_filter.dart';
import '../../data/ytdlp/ytdlp_service.dart';

/// Feeds the home screen: a query in, a filtered list of videos out.
///
/// Every result passes ContentFilter before it is stored, so a blocked or
/// age-restricted video never reaches the UI in the first place.
class FeedProvider extends ChangeNotifier {
  FeedProvider({YtdlpService? service}) : _service = service ?? YtdlpService();

  final YtdlpService _service;

  /// The home surface is Quran content, always. Nothing else is ever
  /// suggested, and nothing is recommended that the user did not ask for.
  static const String quranHomeQuery = 'تلاوة القرآن الكريم';

  List<YtdlpVideo> _items = const <YtdlpVideo>[];
  bool _loading = false;
  String? _error;
  String _query = '';
  bool _home = true;

  List<YtdlpVideo> get items => _items;
  bool get loading => _loading;
  String? get error => _error;
  String get query => _query;
  bool get isHome => _home;

  /// Home is always Quran: one fixed Arabic query, no trending, no picks.
  Future<void> loadHome() => _run(quranHomeQuery, home: true);

  Future<void> search(String query) => _run(query, home: false);

  /// Reels are the short vertical videos: same extractor, same filter, only
  /// short clips, newest first.
  static const String reelsQuery = 'shorts ريلز';

  List<YtdlpVideo> _reels = const <YtdlpVideo>[];
  bool _reelsLoading = false;
  bool _reelsLoaded = false;

  List<YtdlpVideo> get reels => _reels;
  bool get reelsLoading => _reelsLoading;

  Future<void> loadReels({bool force = false}) async {
    if (_reelsLoading || (_reelsLoaded && !force)) {
      return;
    }
    _reelsLoading = true;
    notifyListeners();
    try {
      await ContentFilter.instance.load();
      final List<YtdlpVideo> results = await _service.search(reelsQuery, limit: 25);
      final Set<String> seen = <String>{};
      _reels = results.where((YtdlpVideo v) {
        final bool short = v.durationSeconds > 0 && v.durationSeconds <= 180;
        final bool shortsUrl = v.webpageUrl.contains('/shorts/');
        if (!short && !shortsUrl) {
          return false;
        }
        final String key = v.id.isNotEmpty ? v.id : v.webpageUrl;
        return seen.add(key);
      }).where((YtdlpVideo v) => ContentFilter.instance.allowsResult(
            webpageUrl: v.webpageUrl,
            title: v.title,
            uploader: v.uploader,
            description: v.description,
            ageLimit: v.ageLimit,
            query: reelsQuery,
          )).toList(growable: false);
      _reelsLoaded = true;
    } catch (error) {
      _error = error.toString();
      _reels = const <YtdlpVideo>[];
    } finally {
      _reelsLoading = false;
      notifyListeners();
    }
  }

  Future<void> _run(String query, {required bool home}) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) {
      return;
    }
    _home = home;
    _query = trimmed;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      await ContentFilter.instance.load();
      final Stopwatch watch = Stopwatch()..start();
      final List<YtdlpVideo> results = await _service.search(trimmed, limit: 20);
      watch.stop();
      // ignore: avoid_print
      print('JOETUBE_PERF search_ms=${watch.elapsedMilliseconds} raw=${results.length}');
      // Fail closed: only results the filter can positively vouch for survive.
      // On the home surface the title also has to be Arabic, so no foreign
      // material can leak into the Quran rows.
      // One row per video id: the search endpoint can return the same video
      // more than once, and three copies of one result reads like a bug.
      final Set<String> seen = <String>{};
      final List<YtdlpVideo> unique = results.where((YtdlpVideo v) {
        final String key = v.id.isNotEmpty ? v.id : v.webpageUrl;
        return seen.add(key);
      }).toList(growable: false);
      _items = unique
          .where((YtdlpVideo v) => ContentFilter.instance.allowsResult(
                webpageUrl: v.webpageUrl,
                title: v.title,
                uploader: v.uploader,
                description: v.description,
                ageLimit: v.ageLimit,
                query: trimmed,
                requireArabic: home,
              ))
          .toList(growable: false);
    } catch (error) {
      _error = error.toString();
      _items = const <YtdlpVideo>[];
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
