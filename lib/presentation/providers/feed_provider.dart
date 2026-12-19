// copy: not-ui - the search queries sent to the source, not interface text
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/utils/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/filter/content_filter.dart';
import '../../core/utils/diagnostics.dart';
import '../../core/utils/error_text.dart';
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

  /// How many results the content filter dropped in the last load. An empty
  /// list with a number here is not "nothing yet", it is "everything was
  /// refused", and the screen says which.
  int _hiddenByFilter = 0;

  int get hiddenByFilter => _hiddenByFilter;
  bool _loading = false;
  String? _error;
  String _errorDetail = '';
  String _query = '';
  bool _home = true;

  List<YtdlpVideo> get items => _items;
  bool get loading => _loading;
  String? get error => _error;

  /// The raw tool output, shown only behind the details control.
  String get errorDetail => _errorDetail;
  String get query => _query;
  bool get isHome => _home;

  /// One query per top tab, in the reference app's order: Search, YouTube,
  /// Music, More. A tab with no query is a real surface of its own (the search
  /// field, the site grid), so it fetches nothing instead of pretending to be a
  /// feed. There is no subscriptions tab: the app has no account at all.
  static const List<String> homeCategoryQueries = <String>[
    '',
    'تلاوة القرآن الكريم كامل يوتيوب',
    'تلاوة القرآن الكريم صوتيات',
    '',
  ];

  int _homeCategory = 1;

  int get homeCategory => _homeCategory;

  /// Home is always Quran: one fixed Arabic query per shelf, no trending, no
  /// picks.
  /// The app opens on the YouTube tab, which is the feed the home surface is.
  Future<void> loadHome() => loadHomeCategory(_homeCategory);

  Future<void> loadHomeCategory(int index) async {
    final int safe = index.clamp(0, homeCategoryQueries.length - 1);
    final String query = homeCategoryQueries[safe];
    if (safe == _homeCategory && (_items.isNotEmpty || query.isEmpty)) {
      return;
    }
    _homeCategory = safe;
    if (query.isEmpty) {
      // A tab that is its own surface has no feed to load.
      _items = const <YtdlpVideo>[];
      _hiddenByFilter = 0;
      _error = null;
      notifyListeners();
      return;
    }
    notifyListeners();
    await _run(query, home: true);
  }

  /// The search field on Home. It fills the search slot, not the home shelf:
  /// the results surface draws [searchItems], so writing the rows into [_items]
  /// left the field's own list empty - a search that found twelve results said
  /// "nothing found" - and replaced the shelf behind it at the same time.
  Future<void> search(String query) => searchRemote(query);

  /// Reels are the short vertical videos: same extractor, same filter, only
  /// short clips, newest first.
  static const String reelsQuery = 'shorts ريلز';

  List<YtdlpVideo> _reels = const <YtdlpVideo>[];
  bool _reelsLoading = false;
  bool _reelsLoaded = false;

  List<YtdlpVideo> get reels => _reels;
  bool get reelsLoading => _reelsLoading;

  /// Reels has its own error slot: a failed load used to read as "no reels".
  String? _reelsError;
  String? _reelsErrorDetail;

  String? get reelsError => _reelsError;
  String? get reelsErrorDetail => _reelsErrorDetail;

  Future<void> loadReels({bool force = false}) async {
    if (_reelsLoading || (_reelsLoaded && !force)) {
      return;
    }
    _reelsLoading = true;
    _reelsError = null;
    _reelsErrorDetail = null;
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
      _reelsError = ErrorText.friendly(error);
      _reelsErrorDetail = '${error.toString().trim()}\n\n${await Diagnostics.network()}';
      _reels = const <YtdlpVideo>[];
    } finally {
      _reelsLoading = false;
      notifyListeners();
    }
  }

  /// The search tab has its own slot. Searching must never replace the Quran
  /// rows on Home, so it does not touch [_items].
  List<YtdlpVideo> _searchItems = const <YtdlpVideo>[];
  bool _searchLoading = false;
  String? _searchError;
  String _searchErrorDetail = '';
  String _searchQuery = '';

  List<YtdlpVideo> get searchItems => _searchItems;
  bool get searchLoading => _searchLoading;
  String? get searchError => _searchError;

  String get searchErrorDetail => _searchErrorDetail;
  String get searchQuery => _searchQuery;

  /// Two passes: four rows first so the list is on screen quickly, then the
  /// rest. Both passes go through the same de-duplication and filter.
  Future<void> searchRemote(String query) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) {
      return;
    }
    _searchQuery = trimmed;
    _searchLoading = true;
    _searchError = null;
    _searchItems = const <YtdlpVideo>[];
    notifyListeners();
    final Set<String> seen = <String>{};
    int rawRows = 0;
    void take(List<YtdlpVideo> raw) {
      rawRows += raw.length;
      for (final YtdlpVideo v in raw) {
        final String key = v.id.isNotEmpty ? v.id : v.webpageUrl;
        if (!seen.add(key)) {
          continue;
        }
        final bool allowed = ContentFilter.instance.allowsResult(
          webpageUrl: v.webpageUrl,
          title: v.title,
          uploader: v.uploader,
          description: v.description,
          ageLimit: v.ageLimit,
          query: trimmed,
        );
        if (!allowed) {
          _hiddenByFilter++;
          AppLogger.instance.info(
            'FILTERDROP "${v.title}" reason="${ContentFilter.instance.lastReason}"',
          );
          continue;
        }
        _searchItems = <YtdlpVideo>[..._searchItems, v];
      }
    }

    final Stopwatch watch = Stopwatch()..start();
    try {
      await ContentFilter.instance.load();
      if (ContentFilter.instance.hasFailed) {
        _searchError = 'قائمة الفلتر مش متاحة على الجهاز، فالبحث مقفول. جرّب تعيد تثبيت التطبيق.';
        return;
      }
      take(await _service.search(trimmed, limit: 4));
      AppLogger.instance
          .debug('search first ms=${watch.elapsedMilliseconds} rows=${_searchItems.length}');
      _searchLoading = false;
      notifyListeners();
      take(await _service.search(trimmed, limit: 12));
      AppLogger.instance.debug('search ms=${watch.elapsedMilliseconds} rows=${_searchItems.length}');
      AppLogger.instance.info(
        'SEARCH query="$trimmed" raw=$rawRows shown=${_searchItems.length} dropped=$_hiddenByFilter',
      );
    } catch (error) {
      // A failed search says so outside the app: raw=0 alone cannot tell a
      // network failure from an empty result set.
      AppLogger.instance.error(
        'SEARCHFAIL query="$trimmed" stage=search attempts=1 ms=${watch.elapsedMilliseconds} raw=$rawRows error="${error.toString().trim()}"',
      );
      _searchError = ErrorText.friendly(error);
      _searchErrorDetail = '${error.toString().trim()}\n\n${await Diagnostics.network()}';
    } finally {
      _searchLoading = false;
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
    // Show what we had last time straight away: yt-dlp takes seconds, and a
    // blank screen for half a minute is what "slow" feels like.
    final List<YtdlpVideo> cached = await _readCache(trimmed);
    if (cached.isNotEmpty && _query == trimmed) {
      _items = cached;
      notifyListeners();
    } else if (_query == trimmed) {
      // A new query with nothing cached starts empty, not with the rows of the
      // query the user searched before.
      _items = const <YtdlpVideo>[];
      _hiddenByFilter = 0;
    }
    notifyListeners();
    // Rows already on screen (from the cache) count as seen, so the fresh
    // results add to them instead of repeating them.
    final Set<String> seen = <String>{
      for (final YtdlpVideo v in _items) v.id.isNotEmpty ? v.id : v.webpageUrl,
    };
    // Only a result the filter can positively block is dropped; everything
    // else is shown, and a drop says its reason in the log. One row per video
    // id: the search endpoint can return the same video more than once, and
    // three copies of one result reads like a bug.
    int rawRows = 0;
    int accept(List<YtdlpVideo> raw) {
      int added = 0;
      rawRows += raw.length;
      for (final YtdlpVideo v in raw) {
        final String key = v.id.isNotEmpty ? v.id : v.webpageUrl;
        if (!seen.add(key)) {
          continue;
        }
        final bool allowed = ContentFilter.instance.allowsResult(
          webpageUrl: v.webpageUrl,
          title: v.title,
          uploader: v.uploader,
          description: v.description,
          ageLimit: v.ageLimit,
          query: trimmed,
        );
        if (!allowed) {
          _hiddenByFilter++;
          // Outside the app, so a run can read why a result was dropped
          // instead of inferring it from the code.
          AppLogger.instance.info(
            'FILTERDROP "${v.title}" reason="${ContentFilter.instance.lastReason}"',
          );
          continue;
        }
        _items = <YtdlpVideo>[..._items, v];
        added++;
      }
      return added;
    }

    final Stopwatch watch = Stopwatch()..start();
    try {
      await ContentFilter.instance.load();
      if (ContentFilter.instance.hasFailed) {
        // Fail closed: an unreadable blocklist means nothing is shown, and the
        // screen says why instead of looking like a broken search.
        _error = 'قائمة الفلتر مش متاحة على الجهاز، فالنتايج اتقفلت. جرّب تعيد تثبيت التطبيق.';
        return;
      }
      if (home) {
        final List<YtdlpVideo> results = await _service.search(trimmed, limit: 12);
        accept(results);
        AppLogger.instance.debug('search ms=${watch.elapsedMilliseconds} raw=${results.length}');
      } else {
        // Two passes: the first few results are on screen while the rest are
        // still coming, instead of one blank screen until every row arrives.
        final List<YtdlpVideo> first = await _service.search(trimmed, limit: 4);
        accept(first);
        AppLogger.instance.debug('search first ms=${watch.elapsedMilliseconds} raw=${first.length}');
        _loading = false;
        notifyListeners();
        final List<YtdlpVideo> rest = await _service.search(trimmed, limit: 12);
        accept(rest);
        AppLogger.instance.debug('search rest ms=${watch.elapsedMilliseconds} raw=${rest.length}');
      }
      await _writeCache(trimmed, _items);
      AppLogger.instance.info(
        'SEARCH query="$trimmed" home=$home raw=$rawRows shown=${_items.length} dropped=$_hiddenByFilter',
      );
    } catch (error) {
      AppLogger.instance.error(
        'SEARCHFAIL query="$trimmed" home=$home attempts=1 ms=${watch.elapsedMilliseconds} raw=$rawRows error="${error.toString().trim()}"',
      );
      _error = ErrorText.friendly(error);
      _errorDetail = error.toString();
      if (_items.isEmpty) {
        _items = const <YtdlpVideo>[];
      _hiddenByFilter = 0;
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// The query itself, lower-cased and trimmed, is the key. A hashCode is not
  /// unique, so two different searches could read each other's cached results.
  static String _cacheKey(String query) {
    final String clean = query.trim().toLowerCase();
    final String safe = Uri.encodeComponent(clean);
    return 'feed_cache_$safe';
  }

  Future<List<YtdlpVideo>> _readCache(String query) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_cacheKey(query));
      if (raw == null || raw.isEmpty) {
        return const <YtdlpVideo>[];
      }
      final List<dynamic> rows = jsonDecode(raw) as List<dynamic>;
      return rows
          .whereType<Map<dynamic, dynamic>>()
          .map(YtdlpVideo.fromMap)
          .toList(growable: false);
    } catch (_) {
      return const <YtdlpVideo>[];
    }
  }

  Future<void> _writeCache(String query, List<YtdlpVideo> items) async {
    if (items.isEmpty) {
      return;
    }
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<Map<String, Object?>> rows = items
          .map((YtdlpVideo v) => <String, Object?>{
                'id': v.id,
                'title': v.title,
                'uploader': v.uploader,
                'durationSeconds': v.durationSeconds,
                'thumbnail': v.thumbnail,
                'webpageUrl': v.webpageUrl,
                'url': v.streamUrl,
                'ext': v.ext,
                'filesize': v.filesize,
                'ageLimit': v.ageLimit,
                'isLive': v.isLive,
                'description': v.description,
              })
          .toList(growable: false);
      await prefs.setString(_cacheKey(query), jsonEncode(rows));
    } catch (_) {
      // A cache miss is not worth an error.
    }
  }
}
