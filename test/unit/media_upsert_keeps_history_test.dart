import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/domain/entities/library_entities.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A media row rewritten with ConflictAlgorithm.replace deletes the old row
/// first, and the watch history and favorites cascade on media_id: registering
/// the same video again threw its progress away.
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

  test('re-registering a download keeps the watch history and the favorite', () async {
    await services.mediaRepository.upsert(video);
    await services.libraryRepository.saveProgress(mediaId: 'm1', positionMs: 5000, durationMs: 60000);
    await services.libraryRepository.setFavorite('m1', true);

    // The same video, downloaded again: a new local path, the same media id.
    await services.mediaRepository.upsert(const MediaItem(
      id: 'm1',
      title: 'تلاوة',
      kind: MediaKind.video,
      sourceType: MediaSourceType.directUrl,
      sourceId: 'https://example.test/v.mp4',
      localPath: '/tmp/joetube/m1.mp4',
    ));

    final WatchHistoryEntry? progress = await services.libraryRepository.historyFor('m1');
    expect(progress?.positionMs, 5000,
        reason: 'rewriting a media row must not delete the progress row that points at it');
    expect(await services.libraryRepository.isFavorite('m1'), isTrue,
        reason: 'rewriting a media row must not delete the favorite that points at it');
  });
}
