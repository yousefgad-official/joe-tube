import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../app_services.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/library_entities.dart';
import '../../domain/entities/media_item.dart';
import '../../data/media/library_rescan_service.dart';
import '../../domain/repositories/media_repository.dart';

/// Library, favorites and history, all backed by SQLite.
class LibraryProvider extends ChangeNotifier {
  LibraryProvider(this._services);

  final AppServices _services;

  List<MediaItem> _items = <MediaItem>[];
  List<MediaItem> _favorites = <MediaItem>[];
  List<MediaItem> _historyItems = <MediaItem>[];
  Map<String, WatchHistoryEntry> _historyByMedia = <String, WatchHistoryEntry>{};
  Set<String> _favoriteIds = <String>{};
  List<SearchHistoryEntry> _recentSearches = <SearchHistoryEntry>[];
  bool _loading = false;
  String? _error;
  MediaSort _sort = MediaSort.recent;
  MediaKind? _filterKind;
  String _query = '';
  bool _scanning = false;
  bool _autoScanned = false;

  late final LibraryRescanService _rescan = LibraryRescanService(
    downloadRoot: () => _services.paths.downloadRoot(),
    importService: _services.importService,
    extraRoots: LibraryRescanService.defaultExtraRoots(),
  );

  List<MediaItem> get items => List<MediaItem>.unmodifiable(_items);

  List<MediaItem> get favorites => List<MediaItem>.unmodifiable(_favorites);

  List<MediaItem> get historyItems => List<MediaItem>.unmodifiable(_historyItems);

  List<SearchHistoryEntry> get recentSearches => List<SearchHistoryEntry>.unmodifiable(_recentSearches);

  bool get loading => _loading;

  String? get error => _error;

  MediaSort get sort => _sort;

  MediaKind? get filterKind => _filterKind;

  String get query => _query;

  bool get scanning => _scanning;

  int get videoCount => _items.where((MediaItem i) => i.kind == MediaKind.video).length;

  int get audioCount => _items.where((MediaItem i) => i.kind == MediaKind.audio).length;

  bool isFavorite(String mediaId) => _favoriteIds.contains(mediaId);

  WatchHistoryEntry? historyFor(String mediaId) => _historyByMedia[mediaId];

  Future<void> refresh() async {
    _loading = true;
    notifyListeners();
    try {
      _items = _query.trim().isEmpty
          ? await _services.mediaRepository.list(kind: _filterKind, sort: _sort, limit: 500)
          : await _services.mediaRepository.search(_query, limit: 200);
      // An empty library with files on the phone is the reinstall case: the
      // app's data was cleared and the downloads were not. Walk the folders
      // once, then read the list again.
      if (_items.isEmpty && _query.trim().isEmpty && !_autoScanned) {
        _autoScanned = true;
        final int added = await _scan();
        if (added > 0) {
          _items = await _services.mediaRepository.list(kind: _filterKind, sort: _sort, limit: 500);
        }
      }
      _error = null;
    } catch (error) {
      _error = '$error';
      AppLogger.instance.error('Library refresh failed', error);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Walks the folders the app writes to and imports files the database lost.
  /// Returns how many were added.
  Future<int> rescan() async {
    final int added = await _scan();
    await refresh();
    return added;
  }

  Future<int> _scan() async {
    _scanning = true;
    notifyListeners();
    try {
      return (await _rescan.scan()).imported;
    } catch (error) {
      AppLogger.instance.error('Rescan failed', error);
      return 0;
    } finally {
      _scanning = false;
      notifyListeners();
    }
  }

  Future<void> setSort(MediaSort sort) async {
    _sort = sort;
    await refresh();
  }

  Future<void> setKindFilter(MediaKind? kind) async {
    _filterKind = kind;
    await refresh();
  }

  Future<void> search(String query) async {
    _query = query;
    await refresh();
  }

  Future<void> clearSearch() async {
    _query = '';
    await refresh();
  }

  Future<void> refreshFavorites() async {
    try {
      final List<Favorite> favorites = await _services.libraryRepository.favorites();
      _favoriteIds = favorites.map((Favorite f) => f.mediaId).toSet();
      final List<MediaItem> resolved = <MediaItem>[];
      for (final Favorite favorite in favorites) {
        final MediaItem? item = await _services.mediaRepository.byId(favorite.mediaId);
        if (item != null) {
          resolved.add(item);
        }
      }
      _favorites = resolved;
      notifyListeners();
    } catch (error) {
      AppLogger.instance.error('Favorites refresh failed', error);
    }
  }

  Future<void> refreshHistory() async {
    try {
      final List<WatchHistoryEntry> entries = await _services.libraryRepository.history();
      _historyByMedia = <String, WatchHistoryEntry>{for (final WatchHistoryEntry e in entries) e.mediaId: e};
      final List<MediaItem> resolved = <MediaItem>[];
      for (final WatchHistoryEntry entry in entries) {
        final MediaItem? item = await _services.mediaRepository.byId(entry.mediaId);
        if (item != null) {
          resolved.add(item);
        }
      }
      _historyItems = resolved;
      notifyListeners();
    } catch (error) {
      AppLogger.instance.error('History refresh failed', error);
    }
  }

  Future<void> refreshRecentSearches() async {
    _recentSearches = await _services.libraryRepository.recentSearches();
    notifyListeners();
  }

  Future<void> addSearchTerm(String term, {bool privateMode = false}) async {
    if (privateMode || term.trim().isEmpty) {
      return;
    }
    await _services.libraryRepository.addSearch(term);
    await refreshRecentSearches();
  }

  Future<void> clearSearchHistory() async {
    await _services.libraryRepository.clearSearches();
    _recentSearches = <SearchHistoryEntry>[];
    notifyListeners();
  }

  Future<bool> toggleFavorite(MediaItem item) async {
    final bool next = !isFavorite(item.id);
    await _services.libraryRepository.setFavorite(item.id, next);
    if (next) {
      _favoriteIds.add(item.id);
    } else {
      _favoriteIds.remove(item.id);
    }
    await refreshFavorites();
    return next;
  }

  Future<void> saveProgress({
    required String mediaId,
    required int positionMs,
    required int durationMs,
    required bool privateMode,
  }) async {
    if (privateMode) {
      return;
    }
    await _services.libraryRepository.saveProgress(
      mediaId: mediaId,
      positionMs: positionMs,
      durationMs: durationMs,
    );
  }

  Future<void> removeFromHistory(String mediaId) async {
    await _services.libraryRepository.removeHistory(mediaId);
    await refreshHistory();
  }

  Future<void> clearHistory() async {
    await _services.libraryRepository.clearHistory();
    _historyItems = <MediaItem>[];
    _historyByMedia = <String, WatchHistoryEntry>{};
    notifyListeners();
  }

  Future<int> importFiles(List<String> paths) async {
    final List<MediaItem> imported = await _services.importService.importPaths(paths);
    await refresh();
    return imported.length;
  }

  Future<void> deleteItem(MediaItem item) async {
    // The row and the bytes go together, or the phone keeps a file nobody can
    // see and the free space never comes back.
    final String? path = item.localPath;
    if (path != null && path.isNotEmpty) {
      try {
        final File file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (error) {
        AppLogger.instance.warning('Could not delete the file for ${item.id}', error);
      }
    }
    await _services.mediaRepository.delete(item.id);
    await refresh();
    await refreshFavorites();
    await refreshHistory();
  }

  Future<void> upsertMedia(MediaItem item) async {
    await _services.mediaRepository.upsert(item);
    await refresh();
  }

  Future<AudioMetadata?> metadataFor(String mediaId) => _services.localMediaRepository.metadata(mediaId);

  Future<void> saveMetadata(AudioMetadata metadata) async {
    await _services.localMediaRepository.saveMetadata(metadata);
    notifyListeners();
  }

  Future<List<MediaItem>> continueWatching({int limit = 8}) async {
    final List<MediaItem> out = <MediaItem>[];
    for (final MediaItem item in _historyItems) {
      final WatchHistoryEntry? entry = _historyByMedia[item.id];
      if (entry != null && !entry.isFinished) {
        out.add(item);
      }
      if (out.length >= limit) {
        break;
      }
    }
    return out;
  }
}
