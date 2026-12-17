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

  List<YtdlpVideo> _items = const <YtdlpVideo>[];
  bool _loading = false;
  String? _error;
  String _query = '';

  List<YtdlpVideo> get items => _items;
  bool get loading => _loading;
  String? get error => _error;
  String get query => _query;

  Future<void> search(String query) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) {
      return;
    }
    _query = trimmed;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      await ContentFilter.instance.load();
      final List<YtdlpVideo> results = await _service.search(trimmed, limit: 12);
      _items = results
          .where((YtdlpVideo v) => ContentFilter.instance
              .allowsVideo(webpageUrl: v.webpageUrl, ageLimit: v.ageLimit))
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
