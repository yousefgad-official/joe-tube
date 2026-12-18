import 'package:flutter/foundation.dart';

import '../../app_services.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/playlist.dart';

class PlaylistProvider extends ChangeNotifier {
  PlaylistProvider(this._services);

  final AppServices _services;

  List<Playlist> _playlists = <Playlist>[];
  final Map<String, List<MediaItem>> _itemsCache = <String, List<MediaItem>>{};
  bool _loading = false;

  List<Playlist> get playlists => List<Playlist>.unmodifiable(_playlists);

  bool get loading => _loading;

  List<MediaItem> itemsOf(String playlistId) => List<MediaItem>.unmodifiable(_itemsCache[playlistId] ?? <MediaItem>[]);

  Future<void> refresh() async {
    _loading = true;
    notifyListeners();
    try {
      _playlists = await _services.playlistRepository.all();
    } catch (error) {
      AppLogger.instance.error('Playlist refresh failed', error);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<String> create(String name, {String? description, bool isSmart = false, String? smartQuery}) async {
    final String id = await _services.playlistRepository.create(
      name: name,
      description: description,
      isSmart: isSmart,
      smartQuery: smartQuery,
    );
    await refresh();
    return id;
  }

  Future<void> rename(String id, String name, {String? description}) async {
    await _services.playlistRepository.rename(id, name, description: description);
    await refresh();
  }

  Future<void> delete(String id) async {
    await _services.playlistRepository.delete(id);
    _itemsCache.remove(id);
    await refresh();
  }

  Future<List<MediaItem>> loadItems(String playlistId) async {
    final List<MediaItem> items = await _services.playlistRepository.items(playlistId);
    _itemsCache[playlistId] = items;
    notifyListeners();
    return items;
  }

  Future<void> addItem(String playlistId, MediaItem item) async {
    await _services.playlistRepository.addItem(playlistId, item.id);
    await loadItems(playlistId);
    await refresh();
  }

  Future<void> removeItem(String playlistId, String mediaId) async {
    await _services.playlistRepository.removeItem(playlistId, mediaId);
    await loadItems(playlistId);
    await refresh();
  }

  Future<void> reorder(String playlistId, List<String> mediaIds) async {
    await _services.playlistRepository.reorder(playlistId, mediaIds);
    await loadItems(playlistId);
  }

  Future<List<MediaItem>> duplicates(String playlistId) =>
      _services.playlistRepository.duplicates(playlistId);

  Future<int> removeDuplicates(String playlistId) async {
    final int removed = await _services.playlistRepository.removeDuplicates(playlistId);
    await refresh();
    return removed;
  }

  /// Smart playlists are evaluated from a small, readable rule language:
  /// `kind:audio`, `duration>20m`, `author:name`.
  Future<List<MediaItem>> evaluateSmart(String? query) async {
    if (query == null || query.trim().isEmpty) {
      return <MediaItem>[];
    }
    final List<MediaItem> all = await _services.mediaRepository.list(limit: 1000);
    return all.where((MediaItem item) => matches(item, query)).toList(growable: false);
  }

  bool matches(MediaItem item, String query) {
    for (final String rawClause in query.split('&&')) {
      final String clause = rawClause.trim();
      if (clause.isEmpty) {
        continue;
      }
      if (clause.startsWith('kind:')) {
        final String value = clause.substring(5).trim();
        if (item.kind.name != value) {
          return false;
        }
        continue;
      }
      if (clause.startsWith('author:')) {
        final String value = clause.substring(7).trim().toLowerCase();
        if (!(item.author ?? '').toLowerCase().contains(value)) {
          return false;
        }
        continue;
      }
      final RegExpMatch? longer = RegExp(r'^duration>(\d+)([mhs])$').firstMatch(clause);
      if (longer != null) {
        final int value = int.parse(longer.group(1)!);
        final String unit = longer.group(2)!;
        final int thresholdMs = unit == 'h'
            ? value * 3600000
            : unit == 'm'
                ? value * 60000
                : value * 1000;
        if ((item.durationMs ?? 0) < thresholdMs) {
          return false;
        }
        continue;
      }
      final RegExpMatch? shorter = RegExp(r'^duration<(\d+)([mhs])$').firstMatch(clause);
      if (shorter != null) {
        final int value = int.parse(shorter.group(1)!);
        final String unit = shorter.group(2)!;
        final int thresholdMs = unit == 'h'
            ? value * 3600000
            : unit == 'm'
                ? value * 60000
                : value * 1000;
        if ((item.durationMs ?? 0) > thresholdMs) {
          return false;
        }
        continue;
      }
      if (!item.title.toLowerCase().contains(clause.toLowerCase())) {
        return false;
      }
    }
    return true;
  }
}
