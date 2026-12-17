import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/download/download_engine.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/repositories/sqlite_download_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The download settings are only real if they reach the engine. These pin the
/// two that used to reset to their defaults on every start.
void main() {
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppDatabase database;
  late DownloadEngine engine;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_settings');
    database = AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.database;
    engine = DownloadEngine(
      repository: SqliteDownloadRepository(database),
      paths: AppPaths(downloadRootOverride: tempRoot.path),
    );
  });

  tearDown(() async {
    await engine.dispose();
    await database.close();
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('the concurrency limit can be changed while the engine runs', () {
    expect(engine.maxConcurrent, 3);
    engine.setMaxConcurrent(5);
    expect(engine.maxConcurrent, 5);
  });

  test('the concurrency limit is clamped to the allowed range', () {
    engine.setMaxConcurrent(99);
    expect(engine.maxConcurrent, 8);
    engine.setMaxConcurrent(0);
    expect(engine.maxConcurrent, 1);
  });

  test('the speed limit can be changed while the engine runs', () {
    expect(engine.speedLimitKbps, 0);
    engine.setSpeedLimitKbps(500);
    expect(engine.speedLimitKbps, 500);
    engine.setSpeedLimitKbps(-1);
    expect(engine.speedLimitKbps, 0, reason: 'a negative cap means no cap');
  });
}
