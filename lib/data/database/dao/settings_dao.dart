import 'package:sqflite_common/sqlite_api.dart';

class SettingsDao {
  const SettingsDao(this.db);

  final Database db;

  static const String table = 'app_settings';

  Future<Map<String, String>> readAll() async {
    final List<Map<String, Object?>> rows = await db.query(table);
    return <String, String>{
      for (final Map<String, Object?> row in rows) (row['key']! as String): (row['value'] as String?) ?? '',
    };
  }

  Future<void> writeAll(Map<String, String> values) async {
    final Batch batch = db.batch();
    final String now = DateTime.now().toIso8601String();
    values.forEach((String key, String value) {
      batch.insert(
        table,
        <String, Object?>{'key': key, 'value': value, 'updated_at': now},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    await batch.commit(noResult: true);
  }

  Future<void> write(String key, String value) async {
    await db.insert(
      table,
      <String, Object?>{'key': key, 'value': value, 'updated_at': DateTime.now().toIso8601String()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clear() async {
    await db.delete(table);
  }
}
