import 'package:sqflite/sqflite.dart';

import '../../domain/entities/media_item.dart';
import '../../domain/repositories/media_repository.dart';
import '../database/app_database.dart';
import '../database/dao/media_dao.dart';

class SqliteMediaRepository implements MediaRepository {
  SqliteMediaRepository(this._database);

  final AppDatabase _database;

  Future<MediaDao> get _dao async => MediaDao(await _database.database);

  @override
  Future<List<MediaItem>> list({
    MediaKind? kind,
    MediaSort sort = MediaSort.recent,
    int? limit,
    int offset = 0,
  }) async =>
      (await _dao).list(kind: kind, sort: sort, limit: limit, offset: offset);

  @override
  Future<MediaItem?> byId(String id) async => (await _dao).byId(id);

  @override
  Future<MediaItem?> findBySource(MediaSourceType type, String sourceId) async =>
      (await _dao).findBySource(type, sourceId);

  @override
  Future<List<MediaItem>> search(String query, {int limit = 50}) async =>
      (await _dao).search(query, limit: limit);

  @override
  Future<void> upsert(MediaItem item) async => (await _dao).upsert(item);

  @override
  Future<void> upsertMany(List<MediaItem> items) async => (await _dao).upsertMany(items);

  @override
  Future<void> delete(String id) async => (await _dao).delete(id);

  @override
  Future<int> count({MediaKind? kind}) async => (await _dao).count(kind: kind);

  @override
  Future<List<MediaItem>> withLocalFiles() async => (await _dao).withLocalFiles();

  @override
  Future<List<MediaItem>> byDurationAtLeast(int milliseconds, {int limit = 100}) async =>
      (await _dao).byDurationAtLeast(milliseconds, limit: limit);

  @override
  Future<List<String>> distinctAuthors({int limit = 30}) async =>
      (await _dao).distinctAuthors(limit: limit);

  @override
  Future<void> replaceLocalPath(String oldPath, String newPath) async {
    final Database db = await _database.database;
    await db.update(
      'media_items',
      <String, Object?>{'local_path': newPath},
      where: 'local_path = ?',
      whereArgs: <Object?>[oldPath],
    );
  }

  @override
  Future<void> deleteWhereLocalPath(String path) async {
    final Database db = await _database.database;
    await db.delete('media_items', where: 'local_path = ?', whereArgs: <Object?>[path]);
  }
}
