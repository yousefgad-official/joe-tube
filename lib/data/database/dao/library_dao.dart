import 'package:sqflite_common/sqlite_api.dart';

import '../../../domain/entities/library_entities.dart';

class HistoryDao {
  const HistoryDao(this.db);

  final Database db;

  static const String table = 'watch_history';

  Future<List<WatchHistoryEntry>> recent({int limit = 100}) async {
    final List<Map<String, Object?>> rows =
        await db.query(table, orderBy: 'updated_at DESC', limit: limit);
    return rows.map(_fromRow).toList(growable: false);
  }

  Future<WatchHistoryEntry?> forMedia(String mediaId) async {
    final List<Map<String, Object?>> rows =
        await db.query(table, where: 'media_id = ?', whereArgs: <Object?>[mediaId], limit: 1);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  WatchHistoryEntry _fromRow(Map<String, Object?> row) => WatchHistoryEntry(
        id: row['id']! as String,
        mediaId: row['media_id']! as String,
        positionMs: (row['position_ms'] as num?)?.toInt() ?? 0,
        durationMs: (row['duration_ms'] as num?)?.toInt() ?? 0,
        updatedAt: DateTime.tryParse((row['updated_at'] as String?) ?? '') ?? DateTime.now(),
      );

  Future<void> save({required String mediaId, required int positionMs, required int durationMs}) async {
    await db.insert(
      table,
      <String, Object?>{
        'id': 'wh_$mediaId',
        'media_id': mediaId,
        'position_ms': positionMs,
        'duration_ms': durationMs,
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> remove(String mediaId) async {
    await db.delete(table, where: 'media_id = ?', whereArgs: <Object?>[mediaId]);
  }

  Future<void> clear() async {
    await db.delete(table);
  }
}

class FavoritesDao {
  const FavoritesDao(this.db);

  final Database db;

  static const String table = 'favorites';

  Future<List<Favorite>> all() async {
    final List<Map<String, Object?>> rows = await db.query(table, orderBy: 'added_at DESC');
    return rows
        .map((Map<String, Object?> r) => Favorite(
              mediaId: r['media_id']! as String,
              addedAt: DateTime.tryParse((r['added_at'] as String?) ?? '') ?? DateTime.now(),
            ))
        .toList(growable: false);
  }

  Future<bool> contains(String mediaId) async {
    final List<Map<String, Object?>> rows = await db.query(
      table,
      columns: <String>['media_id'],
      where: 'media_id = ?',
      whereArgs: <Object?>[mediaId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> set(String mediaId, bool value) async {
    if (value) {
      await db.insert(
        table,
        <String, Object?>{
          'media_id': mediaId,
          'added_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } else {
      await db.delete(table, where: 'media_id = ?', whereArgs: <Object?>[mediaId]);
    }
  }
}

class SearchDao {
  const SearchDao(this.db);

  final Database db;

  static const String table = 'search_history';

  Future<void> add(String query) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) {
      return;
    }
    await db.delete(table, where: 'query = ?', whereArgs: <Object?>[trimmed]);
    await db.insert(table, <String, Object?>{
      'id': 'sh_${DateTime.now().microsecondsSinceEpoch}',
      'query': trimmed,
      'created_at': DateTime.now().toIso8601String(),
    });
    await db.rawDelete('''
      DELETE FROM $table WHERE id NOT IN (
        SELECT id FROM $table ORDER BY created_at DESC LIMIT 30
      )
    ''');
  }

  Future<List<SearchHistoryEntry>> recent({int limit = 12}) async {
    final List<Map<String, Object?>> rows =
        await db.query(table, orderBy: 'created_at DESC', limit: limit);
    return rows
        .map((Map<String, Object?> r) => SearchHistoryEntry(
              id: r['id']! as String,
              query: (r['query'] as String?) ?? '',
              createdAt: DateTime.tryParse((r['created_at'] as String?) ?? '') ?? DateTime.now(),
            ))
        .toList(growable: false);
  }

  Future<void> clear() async {
    await db.delete(table);
  }
}
