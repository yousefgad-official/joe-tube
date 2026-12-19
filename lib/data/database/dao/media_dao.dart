import 'package:sqflite_common/sqlite_api.dart';

import '../../../domain/entities/media_item.dart';
import '../../../domain/repositories/media_repository.dart';
import '../../../core/utils/sql_like.dart';

class MediaDao {
  const MediaDao(this.db);

  final Database db;

  static const String table = 'media_items';

  Map<String, Object?> toRow(MediaItem item) => <String, Object?>{
        'id': item.id,
        'title': item.title,
        'kind': item.kind.name,
        'source_type': item.sourceType.name,
        'source_id': item.sourceId,
        'author': item.author,
        'description': item.description,
        'thumbnail_url': item.thumbnailUrl,
        'duration_ms': item.durationMs,
        'published_at': item.publishedAt?.toIso8601String(),
        'created_at': (item.createdAt ?? DateTime.now()).toIso8601String(),
        'updated_at': (item.updatedAt ?? DateTime.now()).toIso8601String(),
        'mime_type': item.mimeType,
        'size_bytes': item.sizeBytes,
        'is_downloadable': item.isDownloadable ? 1 : 0,
        'local_path': item.localPath,
      };

  MediaItem fromRow(Map<String, Object?> row) => MediaItem(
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

  /// Writes a media row without replacing it.
  ///
  /// ConflictAlgorithm.replace deletes the old row first, and watch history,
  /// favorites and playlist membership cascade on media_id: re-registering a
  /// download wiped the viewing history of the same video, and every import did
  /// it again. This updates the row in place and leaves its children alone.
  Future<void> upsert(MediaItem item) async {
    await _write(db, toRow(item));
  }

  Future<void> upsertMany(List<MediaItem> items) async {
    if (items.isEmpty) {
      return;
    }
    await db.transaction((Transaction txn) async {
      for (final MediaItem item in items) {
        await _write(txn, toRow(item));
      }
    });
  }

  Future<void> _write(DatabaseExecutor executor, Map<String, Object?> row) async {
    final int updated = await executor.update(
      table,
      row,
      where: 'id = ?',
      whereArgs: <Object?>[row['id']],
    );
    if (updated == 0) {
      await executor.insert(table, row, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  Future<MediaItem?> byId(String id) async {
    final List<Map<String, Object?>> rows =
        await db.query(table, where: 'id = ?', whereArgs: <Object?>[id], limit: 1);
    return rows.isEmpty ? null : fromRow(rows.first);
  }

  Future<MediaItem?> findBySource(MediaSourceType type, String sourceId) async {
    final List<Map<String, Object?>> rows = await db.query(
      table,
      where: 'source_type = ? AND source_id = ?',
      whereArgs: <Object?>[type.name, sourceId],
      limit: 1,
    );
    return rows.isEmpty ? null : fromRow(rows.first);
  }

  Future<List<MediaItem>> list({
    MediaKind? kind,
    MediaSort sort = MediaSort.recent,
    int? limit,
    int offset = 0,
  }) async {
    final String orderBy = switch (sort) {
      MediaSort.recent => 'updated_at DESC',
      MediaSort.title => 'title COLLATE NOCASE ASC',
      MediaSort.duration => 'duration_ms DESC',
    };
    final List<Map<String, Object?>> rows = await db.query(
      table,
      where: kind == null ? null : 'kind = ?',
      whereArgs: kind == null ? null : <Object?>[kind.name],
      orderBy: orderBy,
      limit: limit,
      offset: offset == 0 ? null : offset,
    );
    return rows.map(fromRow).toList(growable: false);
  }

  Future<List<MediaItem>> search(String query, {int limit = 50}) async {
    // `%` and `_` in the query are text the user typed, not wildcards.
    final String like = '%${escapeLike(query.trim())}%';
    final List<Map<String, Object?>> rows = await db.query(
      table,
      where: r"title LIKE ? ESCAPE '\' OR author LIKE ? ESCAPE '\' "
          r"OR description LIKE ? ESCAPE '\'",
      whereArgs: <Object?>[like, like, like],
      orderBy: 'updated_at DESC',
      limit: limit,
    );
    return rows.map(fromRow).toList(growable: false);
  }

  Future<void> delete(String id) async {
    await db.delete(table, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<int> count({MediaKind? kind}) async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      kind == null ? 'SELECT COUNT(*) AS c FROM $table' : 'SELECT COUNT(*) AS c FROM $table WHERE kind = ?',
      kind == null ? null : <Object?>[kind.name],
    );
    return (rows.first['c'] as num?)?.toInt() ?? 0;
  }

  Future<List<MediaItem>> withLocalFiles() async {
    final List<Map<String, Object?>> rows = await db.query(
      table,
      where: "local_path IS NOT NULL AND local_path != ''",
      orderBy: 'updated_at DESC',
    );
    return rows.map(fromRow).toList(growable: false);
  }

  Future<List<MediaItem>> byDurationAtLeast(int milliseconds, {int limit = 100}) async {
    final List<Map<String, Object?>> rows = await db.query(
      table,
      where: 'duration_ms IS NOT NULL AND duration_ms >= ?',
      whereArgs: <Object?>[milliseconds],
      orderBy: 'duration_ms DESC',
      limit: limit,
    );
    return rows.map(fromRow).toList(growable: false);
  }

  Future<List<String>> distinctAuthors({int limit = 30}) async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT DISTINCT author FROM $table WHERE author IS NOT NULL AND author != "" LIMIT ?',
      <Object?>[limit],
    );
    return rows
        .map((Map<String, Object?> r) => (r['author'] as String?) ?? '')
        .where((String s) => s.isNotEmpty)
        .toList(growable: false);
  }
}
