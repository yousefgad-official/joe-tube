import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/utils/logger.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/library_entities.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/repositories/backup_repository.dart';
import '../../domain/repositories/library_repository.dart';
import '../../domain/repositories/local_media_repository.dart';
import '../../domain/repositories/media_repository.dart';
import '../../domain/repositories/playlist_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../platform/app_paths.dart';

/// Backup is a single JSON file holding the library, playlists, settings and
/// history. No media bytes are copied, and nothing leaves the device.
class JsonBackupRepository implements BackupRepository {
  JsonBackupRepository({
    required MediaRepository media,
    required PlaylistRepository playlists,
    required LibraryRepository library,
    required SettingsRepository settings,
    required LocalMediaRepository localMedia,
    required AppPaths paths,
  })  : _media = media,
        _playlists = playlists,
        _library = library,
        _settings = settings,
        _localMedia = localMedia,
        _paths = paths;

  final MediaRepository _media;
  final PlaylistRepository _playlists;
  final LibraryRepository _library;
  final SettingsRepository _settings;
  final LocalMediaRepository _localMedia;
  final AppPaths _paths;

  static const int formatVersion = 1;

  @override
  Future<BackupResult> export() async {
    final List<MediaItem> items = await _media.list(limit: 10000);
    final List<Map<String, Object?>> playlistData = await _playlists.exportJson();
    final Map<String, String> settings = await _settings.raw();
    final List<WatchHistoryEntry> historyEntries = await _library.history(limit: 5000);
    // Favorites were not in the file at all, so a backup could never bring them
    // back, and a restore rewrote every media row and cascaded them away.
    final List<String> favorites = (await _library.favorites())
        .map((Favorite favorite) => favorite.mediaId)
        .toList(growable: false);
    final List<Map<String, Object?>> history = historyEntries
        .map((WatchHistoryEntry entry) => <String, Object?>{
              'mediaId': entry.mediaId,
              'positionMs': entry.positionMs,
              'durationMs': entry.durationMs,
              'updatedAt': entry.updatedAt.toIso8601String(),
            })
        .toList(growable: false);

    final Map<String, Object?> payload = <String, Object?>{
      'app': 'Joe Tube',
      'formatVersion': formatVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'media': items.map((MediaItem item) => item.toJson()).toList(growable: false),
      'playlists': playlistData,
      'settings': settings,
      'history': history,
      'favorites': favorites,
    };

    final Directory dir = await _paths.backupDirectory();
    final String stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final File file = File(p.join(dir.path, 'joetube-backup-$stamp.json'));
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
    return BackupResult(
      path: file.path,
      bytes: await file.length(),
      items: items.length,
      playlists: playlistData.length,
    );
  }

  @override
  Future<RestoreResult> restore(String path) async {
    final File file = File(path);
    if (!file.existsSync()) {
      throw const FileSystemException('Backup file not found');
    }
    final Object? decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Not a Joe Tube backup');
    }
    // Nothing is written until the whole file has been read and understood: a
    // half-applied restore used to leave the library mixed with a broken file.
    // A file written before the field existed is a version 1 backup.
    final Object version = decoded['formatVersion'] ?? formatVersion;
    if (version is! int || version > formatVersion) {
      throw FormatException(
        'Backup version $version is not supported by this build ($formatVersion).',
      );
    }
    final List<Object?> rawItems = (decoded['media'] as List<Object?>?) ?? <Object?>[];
    final List<MediaItem> items = rawItems
        .whereType<Map<String, Object?>>()
        .map((Map<String, Object?> json) => MediaItem.fromJson(json))
        .toList(growable: false);
    final List<Object?> rawPlaylists =
        (decoded['playlists'] as List<Object?>?) ?? <Object?>[];
    final List<Map<String, Object?>> playlists =
        rawPlaylists.whereType<Map<String, Object?>>().toList(growable: false);
    final Map<String, Object?> rawSettings =
        (decoded['settings'] as Map<String, Object?>?) ?? <String, Object?>{};
    final List<Object?> rawHistory = (decoded['history'] as List<Object?>?) ?? <Object?>[];
    final List<Object?> rawFavorites = (decoded['favorites'] as List<Object?>?) ?? <Object?>[];

    await _media.upsertMany(items);

    // After the rows are written, not before: a favorite points at a media id,
    // and the row has to exist for the favorite to mean anything.
    for (final Object? favorite in rawFavorites) {
      if (favorite is String && favorite.isNotEmpty) {
        await _library.setFavorite(favorite, true);
      }
    }

    final int playlistItems = await _playlists.importJson(playlists);

    final AppSettings settings = AppSettings.fromMap(<String, String>{
      for (final MapEntry<String, Object?> entry in rawSettings.entries) entry.key: '${entry.value}',
    });
    await _settings.save(settings);

    for (final Object? entry in rawHistory) {
      if (entry is! Map<String, Object?>) {
        continue;
      }
      final String? mediaId = entry['mediaId'] as String?;
      if (mediaId == null) {
        continue;
      }
      await _library.saveProgress(
        mediaId: mediaId,
        positionMs: (entry['positionMs'] as num?)?.toInt() ?? 0,
        durationMs: (entry['durationMs'] as num?)?.toInt() ?? 0,
      );
    }

    AppLogger.instance.info('Restored backup from $path');
    return RestoreResult(items: items.length, playlists: playlistItems, settings: rawSettings.length);
  }

  Future<int> localFileCount() async => (await _localMedia.allFiles()).length;
}
