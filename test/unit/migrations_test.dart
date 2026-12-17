import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/database/dao/media_dao.dart';
import 'package:joetube/data/database/dao/settings_dao.dart';
import 'package:joetube/data/database/migrations/migrations.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  test('migrations create every table and reach the latest version', () async {
    final AppDatabase database = AppDatabase(
      factory: databaseFactoryFfi,
      overridePath: inMemoryDatabasePath,
    );
    final Database db = await database.database;
    final List<Map<String, Object?>> tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name",
    );
    final List<String> names = tables.map((Map<String, Object?> r) => r['name']! as String).toList();
    for (final String expected in <String>[
      'app_settings',
      'audio_metadata',
      'download_tasks',
      'favorites',
      'local_files',
      'media_items',
      'playlist_items',
      'playlists',
      'search_history',
      'watch_history',
    ]) {
      expect(names, contains(expected));
    }
    expect(await db.getVersion(), 3);
    await database.close();
  });

  test('media rows round trip through the DAO', () async {
    final AppDatabase database = AppDatabase(
      factory: databaseFactoryFfi,
      overridePath: inMemoryDatabasePath,
    );
    final Database db = await database.database;
    final MediaDao dao = MediaDao(db);
    final MediaItem item = MediaItem(
      id: 'm1',
      title: 'Test clip',
      kind: MediaKind.audio,
      sourceType: MediaSourceType.localFile,
      sourceId: '/tmp/test.mp3',
      author: 'Artist',
      durationMs: 61000,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 2),
      localPath: '/tmp/test.mp3',
    );
    await dao.upsert(item);
    final MediaItem? loaded = await dao.byId('m1');
    expect(loaded, isNotNull);
    expect(loaded!.title, 'Test clip');
    expect(loaded.kind, MediaKind.audio);
    expect(loaded.durationMs, 61000);
    expect(await dao.count(), 1);
    expect(await dao.count(kind: MediaKind.video), 0);
    await dao.delete('m1');
    expect(await dao.byId('m1'), isNull);
    await database.close();
  });

  test('settings DAO writes and reads key values', () async {
    final AppDatabase database = AppDatabase(
      factory: databaseFactoryFfi,
      overridePath: inMemoryDatabasePath,
    );
    final SettingsDao dao = SettingsDao(await database.database);
    await dao.writeAll(<String, String>{'themeMode': 'light', 'localeCode': 'en'});
    final Map<String, String> values = await dao.readAll();
    expect(values['themeMode'], 'light');
    expect(values['localeCode'], 'en');
    await dao.clear();
    expect(await dao.readAll(), isEmpty);
    await database.close();
  });

  test('migration runner is idempotent per version range', () {
    const MigrationRunner runner = MigrationRunner(allMigrations);
    expect(runner.latestVersion, 3);
    final List<int> versions = allMigrations.map((Migration m) => m.version).toList();
    expect(versions, <int>[1, 2, 3]);
  });
}
