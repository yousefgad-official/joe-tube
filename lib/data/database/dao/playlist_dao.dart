import 'package:sqflite_common/sqlite_api.dart';

import '../../../domain/entities/media_item.dart';
import '../../../domain/entities/playlist.dart';
import 'media_dao.dart';

class PlaylistDao {
  const PlaylistDao(this.db);

  final Database db;

  static const String playlists = 'playlists';
  static const String items = 'playlist_items';

  Playlist _playlistFromRow(Map<String, Object?> row) => Playlist(
        id: row['id']! as String,
        name: (row['name'] as String?) ?? '',
        description: row['description'] as String?,
        isSmart: (row['is_smart'] as num?) == 1,
        smartQuery: row['smart_query'] as String?,
        createdAt: DateTime.tryParse((row['created_at'] as String?) ?? ''),
        updatedAt: DateTime.tryParse((row['updated_at'] as String?) ?? ''),
        itemCount: (row['item_count'] as num?)?.toInt() ?? 0,
      );

  Future<List<Playlist>> all() async {
    final List<Map<String, Object?>> rows = await db.rawQuery('''
      SELECT p.*, (SELECT COUNT(*) FROM $items i WHERE i.playlist_id = p.id) AS item_count
      FROM $playlists p
      ORDER BY p.updated_at DESC
    ''');
    return rows.map(_playlistFromRow).toList(growable: false);
  }

  Future<Playlist?> byId(String id) async {
    final List<Map<String, Object?>> rows = await db.rawQuery('''
      SELECT p.*, (SELECT COUNT(*) FROM $items i WHERE i.playlist_id = p.id) AS item_count
      FROM $playlists p WHERE p.id = ?
    ''', <Object?>[id]);
    return rows.isEmpty ? null : _playlistFromRow(rows.first);
  }

  /// Insert or update the playlist row itself.
  ///
  /// ConflictAlgorithm.replace deleted the row before writing it, and the
  /// playlist's items cascade on the playlist id: saving a playlist twice threw
  /// its contents away.
  Future<void> insert(Playlist playlist) async {
    final Map<String, Object?> row = <String, Object?>{
      'id': playlist.id,
      'name': playlist.name,
      'description': playlist.description,
      'is_smart': playlist.isSmart ? 1 : 0,
      'smart_query': playlist.smartQuery,
      'created_at': (playlist.createdAt ?? DateTime.now()).toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    };
    final int updated = await db.update(
      playlists,
      row,
      where: 'id = ?',
      whereArgs: <Object?>[playlist.id],
    );
    if (updated == 0) {
      await db.insert(playlists, row, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  Future<void> update(Playlist playlist) async {
    await db.update(
      playlists,
      <String, Object?>{
        'name': playlist.name,
        'description': playlist.description,
        'smart_query': playlist.smartQuery,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[playlist.id],
    );
  }

  Future<void> delete(String id) async {
    await db.delete(playlists, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<void> touch(String playlistId) async {
    await db.update(
      playlists,
      <String, Object?>{'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: <Object?>[playlistId],
    );
  }

  Future<List<MediaItem>> itemsOf(String playlistId) async {
    final List<Map<String, Object?>> rows = await db.rawQuery('''
      SELECT m.* FROM ${MediaDao.table} m
      INNER JOIN $items i ON i.media_id = m.id
      WHERE i.playlist_id = ?
      ORDER BY i.position ASC
    ''', <Object?>[playlistId]);
    return rows.map((Map<String, Object?> r) => _mediaFromRow(r)).toList(growable: false);
  }

  MediaItem _mediaFromRow(Map<String, Object?> row) => MediaItem(
        id: row['id']! as String,
        title: (row['title'] as String?) ?? '',
        kind: (row['kind'] as String?) == 'audio' ? MediaKind.audio : MediaKind.video,
        sourceType: MediaSourceTypeX.fromKey(row['source_type'] as String?),
        sourceId: (row['source_id'] as String?) ?? '',
        author: row['author'] as String?,
        description: row['description'] as String?,
        thumbnailUrl: row['thumbnail_url'] as String?,
        durationMs: (row['duration_ms'] as num?)?.toInt(),
        publishedAt: DateTime.tryParse((row['published_at'] as String?) ?? ''),
        createdAt: DateTime.tryParse((row['created_at'] as String?) ?? ''),
        updatedAt: DateTime.tryParse((row['updated_at'] as String?) ?? ''),
        mimeType: row['mime_type'] as String?,
        sizeBytes: (row['size_bytes'] as num?)?.toInt(),
        isDownloadable: (row['is_downloadable'] as num?) == 1,
        localPath: row['local_path'] as String?,
      );

  Future<void> addItem(String playlistId, String mediaId) async {
    final List<Map<String, Object?>> existing = await db.query(
      items,
      where: 'playlist_id = ? AND media_id = ?',
      whereArgs: <Object?>[playlistId, mediaId],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return;
    }
    final List<Map<String, Object?>> maxRow = await db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) AS p FROM $items WHERE playlist_id = ?',
      <Object?>[playlistId],
    );
    final int position = ((maxRow.first['p'] as num?)?.toInt() ?? -1) + 1;
    await db.insert(items, <String, Object?>{
      'id': 'pli_${DateTime.now().microsecondsSinceEpoch}_${mediaId.hashCode.abs()}',
      'playlist_id': playlistId,
      'media_id': mediaId,
      'position': position,
      'added_at': DateTime.now().toIso8601String(),
    });
    await touch(playlistId);
  }

  Future<void> removeItem(String playlistId, String mediaId) async {
    await db.delete(items, where: 'playlist_id = ? AND media_id = ?', whereArgs: <Object?>[playlistId, mediaId]);
    await touch(playlistId);
  }

  Future<void> reorder(String playlistId, List<String> mediaIds) async {
    final Batch batch = db.batch();
    for (int i = 0; i < mediaIds.length; i++) {
      batch.update(
        items,
        <String, Object?>{'position': i},
        where: 'playlist_id = ? AND media_id = ?',
        whereArgs: <Object?>[playlistId, mediaIds[i]],
      );
    }
    await batch.commit(noResult: true);
    await touch(playlistId);
  }

  /// Media that appears more than once in one playlist. Counting across every
  /// playlist made a song that sits in two lists look like a duplicate that
  /// [removeDuplicates] then never removed.
  Future<List<MediaItem>> duplicates(String playlistId) async {
    final List<Map<String, Object?>> rows = await db.rawQuery('''
      SELECT m.* FROM ${MediaDao.table} m
      WHERE m.id IN (
        SELECT media_id FROM $items WHERE playlist_id = ?
        GROUP BY media_id HAVING COUNT(*) > 1
      )
      ORDER BY m.title
    ''', <Object?>[playlistId]);
    return rows.map(_mediaFromRow).toList(growable: false);
  }

  Future<int> removeDuplicates(String playlistId) async {
    final List<Map<String, Object?>> rows = await db.rawQuery('''
      SELECT id, playlist_id, media_id, position FROM $items
      WHERE playlist_id = ? ORDER BY playlist_id, media_id, position
    ''', <Object?>[playlistId]);
    final Set<String> seen = <String>{};
    final List<String> toDelete = <String>[];
    for (final Map<String, Object?> row in rows) {
      final String key = '${row['playlist_id']}:${row['media_id']}';
      if (!seen.add(key)) {
        toDelete.add(row['id']! as String);
      }
    }
    for (final String id in toDelete) {
      await db.delete(items, where: 'id = ?', whereArgs: <Object?>[id]);
    }
    return toDelete.length;
  }

  Future<List<Map<String, Object?>>> exportAll() async {
    final List<Map<String, Object?>> rows = await db.query(playlists);
    final List<Map<String, Object?>> out = <Map<String, Object?>>[];
    for (final Map<String, Object?> row in rows) {
      final List<Map<String, Object?>> itemRows = await db.query(
        items,
        where: 'playlist_id = ?',
        whereArgs: <Object?>[row['id']],
        orderBy: 'position ASC',
      );
      out.add(<String, Object?>{
        'playlist': row,
        'items': itemRows,
      });
    }
    return out;
  }

  Future<int> importAll(List<Map<String, Object?>> data) async {
    int imported = 0;
    for (final Map<String, Object?> entry in data) {
      final Map<String, Object?>? playlistRow = entry['playlist'] as Map<String, Object?>?;
      if (playlistRow == null) {
        continue;
      }
      final Playlist playlist = _playlistFromRow(playlistRow);
      await insert(playlist);
      final List<Object?> rawItems = (entry['items'] as List<Object?>?) ?? <Object?>[];
      for (final Object? raw in rawItems) {
        if (raw is! Map<String, Object?>) {
          continue;
        }
        final String? mediaId = raw['media_id'] as String?;
        if (mediaId == null) {
          continue;
        }
        await addItem(playlist.id, mediaId);
        imported++;
      }
    }
    return imported;
  }
}
