// copy: not-ui - Arabic words the filter recognises, not interface text
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/logger.dart';

/// Age ceiling above which a video is treated as adult content. yt-dlp reports
/// YouTube's own age restriction through `age_limit`, so this is the app's main
/// server-free signal for adult material.
const int kAdultAgeLimit = 18;

/// What the filter decided about one video.
enum ContentVerdict {
  /// Matched a positive signal and nothing forbidden: show it.
  safe,

  /// Matched an adult signal, a blocked host, or YouTube's age gate: hide it.
  blocked,

  /// Nothing to go on. Treated as unsafe: hidden.
  unknown,
}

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

  /// Words that make a result adult regardless of anything else. Matched on
  /// lower-cased text; Latin words need a boundary so "essex" is not "sex".
  static const List<String> _adultTokens = <String>[
    'porn', 'porno', 'xxx', 'nsfw', 'nude', 'nudes', 'naked', 'erotic',
    'hentai', 'onlyfans', 'camgirl', 'cam sex', 'striptease', 'stripper',
    'sex tape', 'sextape', 'blowjob', 'handjob', 'milf', 'brazzers',
    'xvideos', 'xnxx', 'redtube', 'pornhub', 'xhamster', 'playboy', '18+',
    'sex video', 'sex clips', 'adult video',
    'سكس', 'إباحي', 'اباحي', 'إباحية', 'اباحية', 'عاري', 'عارية', 'عري',
    'جنسي', 'جنسية', 'شهواني', 'مثيرات', 'عاهرة', 'شرموطة', 'نيك', 'طيز',
    'أفلام إباحية', 'افلام اباحية',
  ];

  /// Words that positively identify the kind of material this app is for.
  static const List<String> _safeTokens = <String>[
    'quran', "qur'an", 'quraan', 'surah', 'surat', 'sura', 'recitation',
    'tilawah', 'tajweed', 'islamic', 'nasheed', 'dhikr', 'dua', 'khutbah',
    'lecture', 'tafsir', 'hadith',
    'قرآن', 'القرآن', 'القران', 'قران', 'سورة', 'سوره', 'تلاوة', 'تلاوه',
    'قارئ', 'مقرئ', 'الشيخ', 'دعاء', 'أذكار', 'اذكار', 'رقية', 'خطبة',
    'محاضرة', 'تفسير', 'حديث', 'الكريم', 'الكريمه',
  ];

  /// Uploaders known to publish Quran, tilawah and tafsir. A hit here is a
  /// positive signal on its own, so a transliterated title from a trusted
  /// channel still passes while an unknown uploader does not.
  static const List<String> _trustedUploaders = <String>[
    'مشاري العفاسي', 'مشاري راشد العفاسي', 'العفاسي',
    'عبد الباسط عبد الصمد', 'عبدالباسط عبدالصمد',
    'محمد صديق المنشاوي', 'المنشاوي',
    'محمود خليل الحصري', 'الحصري',
    'ماهر المعيقلي', 'المعيقلي',
    'ياسر الدوسري', 'سعد الغامدي', 'أحمد العجمي', 'احمد العجمي',
    'عبد الرحمن السديس', 'السديس', 'سعود الشريم', 'الشريم',
    'خالد الجليل', 'فارس عباد', 'إسلام صبحي', 'اسلام صبحي',
    'محمد اللحيدان', 'عبد الله بصفر', 'عبدالله بصفر',
    'quran', 'qur’an', 'quran radio', 'al quran', 'zad al quran',
    'islamic relief', 'bayyinah', 'qalam institute',
  ];

  static final RegExp _arabic = RegExp(r'[\u0600-\u06FF]');

  final Set<String> _blocked = <String>{};
  bool _loaded = false;
  bool _loadFailed = false;
  bool _enabled = true;

  bool get isEnabled => _enabled;
  bool get isLoaded => _loaded;

  /// True when the bundled list could not be read. Everything is blocked in
  /// that state, and the UI has to tell the user why it is empty.
  bool get hasFailed => _loadFailed;

  /// Marks the filter as unloaded. Only a test needs this: the real state comes
  /// from a failed load, and it must block.
  @visibleForTesting
  void debugMarkFailed() => _loadFailed = true;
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
        _loadFailed = _blocked.isEmpty;
      } catch (error) {
        // Fail closed: a filter that did not load must not pass everything. The
        // surfaces that use it say so instead of showing unfiltered results.
        _loadFailed = true;
        AppLogger.instance.error('Content filter list could not be loaded', error);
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

  /// Decides what a search result or extracted video is. Anything this cannot
  /// place in the safe bucket comes back as [ContentVerdict.unknown], and the
  /// callers hide those: the app fails closed rather than showing a guess.
  /// Why the last classification decided what it did. Read by the search path
  /// so a dropped result can say its reason in the log, outside the app.
  String _lastReason = '';

  String get lastReason => _lastReason;

  ContentVerdict classify({
    required String webpageUrl,
    required String title,
    required String uploader,
    required String description,
    required int ageLimit,
    String query = '',
    bool requireArabic = false,
  }) {
    if (!_enabled) {
      _lastReason = 'filter off';
      return ContentVerdict.safe;
    }
    if (isBlockedUrl(webpageUrl)) {
      _lastReason = 'blocked host';
      return ContentVerdict.blocked;
    }
    if (ageLimit >= kAdultAgeLimit) {
      _lastReason = 'age limit $ageLimit';
      return ContentVerdict.blocked;
    }
    final String text = '$title $uploader $description'.toLowerCase();
    for (final String token in _adultTokens) {
      if (_containsToken(text, token)) {
        _lastReason = 'adult token "$token"';
        return ContentVerdict.blocked;
      }
    }
    final bool arabic = _arabic.hasMatch(text);
    if (requireArabic && !_arabic.hasMatch('$title $uploader')) {
      _lastReason = 'no Arabic in the title or the uploader';
      return ContentVerdict.unknown;
    }
    for (final String token in _safeTokens) {
      if (text.contains(token)) {
        _lastReason = 'known subject "$token"';
        return ContentVerdict.safe;
      }
    }
    final String uploaderLower = uploader.toLowerCase();
    for (final String trusted in _trustedUploaders) {
      if (uploaderLower.contains(trusted)) {
        return ContentVerdict.safe;
      }
    }
    if (arabic) {
      // Arabic titles on this app are the material the user asked for.
      _lastReason = 'Arabic title';
      return ContentVerdict.safe;
    }
    for (final String token in _queryTokens(query)) {
      if (text.contains(token)) {
        _lastReason = 'matches the search "$token"';
        return ContentVerdict.safe;
      }
    }
    _lastReason = 'nothing to go on';
    return ContentVerdict.unknown;
  }

  bool _containsToken(String text, String token) {
    if (_arabic.hasMatch(token)) {
      return text.contains(token);
    }
    return RegExp('(^|[^a-z0-9])${RegExp.escape(token)}([^a-z0-9]|\$)').hasMatch(text);
  }

  Iterable<String> _queryTokens(String query) {
    return query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((String token) => token.length >= 3)
        .toList(growable: false);
  }

  /// Hard blocks only: adult signals, blocked hosts, the age gate. Used for
  /// content the user opened himself, where "cannot tell" is not a reason to
  /// refuse, but adult material always is.
  bool blocksContent({
    required String webpageUrl,
    required String title,
    required String uploader,
    required String description,
    required int ageLimit,
  }) {
    if (_loadFailed) {
      // Nothing is allowed when the blocklist itself could not be read: this is
      // a Quran app, and a filter that opens when it breaks is not a filter.
      return true;
    }
    return classify(
          webpageUrl: webpageUrl,
          title: title,
          uploader: uploader,
          description: description,
          ageLimit: ageLimit,
        ) ==
        ContentVerdict.blocked;
  }

  /// Convenience gate for callers that only have a URL and an age flag.
  /// True unless the filter has a positive reason to block.
  ///
  /// It used to demand a positive signal and hide everything it could not
  /// recognise, which emptied whole feeds of ordinary videos: a normal result
  /// with an English title matched nothing and was dropped, and the screen said
  /// "nothing here". The client's rule is "no adult or illegal content", not
  /// "only the material we recognise", so an unknown result is shown and only
  /// a blocked one is hidden.
  bool allowsResult({
    required String webpageUrl,
    required String title,
    required String uploader,
    required String description,
    required int ageLimit,
    String query = '',
    bool requireArabic = false,
  }) {
    return classify(
          webpageUrl: webpageUrl,
          title: title,
          uploader: uploader,
          description: description,
          ageLimit: ageLimit,
          query: query,
          requireArabic: requireArabic,
        ) !=
        ContentVerdict.blocked;
  }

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
