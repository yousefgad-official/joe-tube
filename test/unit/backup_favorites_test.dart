import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/domain/entities/library_entities.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:joetube/domain/repositories/backup_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The backup never carried the favorites, and the restore rewrote every media
/// row - so a favorite could not survive a backup, and was wiped by a restore.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory root;
  late AppServices services;

  const MediaItem video = MediaItem(
    id: 'm1',
    title: 'تلاوة',
    kind: MediaKind.video,
    sourceType: MediaSourceType.directUrl,
    sourceId: 'https://example.test/v.mp4',
  );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('joetube_backup');
    final AppDatabase database =
        AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
    services = AppServices(
      database: database,
      paths: AppPaths(downloadRootOverride: root.path, supportRootOverride: root.path),
    );
  });

  tearDown(() async {
    await services.database.close();
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  test('a backup carries the favorites and a restore puts them back', () async {
    await services.mediaRepository.upsert(video);
    await services.libraryRepository.setFavorite('m1', true);

    final BackupResult exported = await services.backupRepository.export();
    await services.libraryRepository.setFavorite('m1', false);

    await services.backupRepository.restore(exported.path);

    expect(await services.libraryRepository.isFavorite('m1'), isTrue,
        reason: 'a restore must not be the step that loses a favorite');
  });
}
