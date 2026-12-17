import 'package:sqflite_common/sqlite_api.dart';

import '../../../domain/entities/download_task.dart';

class DownloadDao {
  const DownloadDao(this.db);

  final Database db;

  static const String table = 'download_tasks';

  Future<List<DownloadTask>> all() async {
    final List<Map<String, Object?>> rows = await db.query(table, orderBy: 'created_at DESC');
    return rows.map(DownloadTask.fromMap).toList(growable: false);
  }

  Future<DownloadTask?> byId(String id) async {
    final List<Map<String, Object?>> rows =
        await db.query(table, where: 'id = ?', whereArgs: <Object?>[id], limit: 1);
    return rows.isEmpty ? null : DownloadTask.fromMap(rows.first);
  }

  Future<void> upsert(DownloadTask task) async {
    await db.insert(table, task.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> delete(String id) async {
    await db.delete(table, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<void> clearFinished() async {
    await db.delete(
      table,
      where: "status IN ('completed', 'canceled')",
    );
  }

  Future<DownloadTask?> nextQueued() async {
    final List<Map<String, Object?>> rows = await db.query(
      table,
      where: "status = 'queued'",
      orderBy: 'priority DESC, created_at ASC',
      limit: 1,
    );
    return rows.isEmpty ? null : DownloadTask.fromMap(rows.first);
  }

  Future<List<DownloadTask>> byStatus(DownloadStatus status) async {
    final List<Map<String, Object?>> rows = await db.query(
      table,
      where: 'status = ?',
      whereArgs: <Object?>[status.name],
      orderBy: 'created_at DESC',
    );
    return rows.map(DownloadTask.fromMap).toList(growable: false);
  }

  Future<bool> existsCompletedForUrl(String url) async {
    final List<Map<String, Object?>> rows = await db.query(
      table,
      columns: <String>['id'],
      where: "url = ? AND status = 'completed'",
      whereArgs: <Object?>[url],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<int> totalDownloadedBytes() async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      "SELECT COALESCE(SUM(bytes_downloaded), 0) AS total FROM $table WHERE status = 'completed'",
    );
    return (rows.first['total'] as num?)?.toInt() ?? 0;
  }

  /// Marks tasks that were mid-flight when the app closed so they can resume.
  Future<int> recoverInterrupted() async {
    return db.update(
      table,
      <String, Object?>{'status': DownloadStatus.paused.name},
      where: "status IN ('running', 'merging')",
    );
  }
}
